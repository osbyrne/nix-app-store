import Foundation

private final class AtomicFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var _value: Bool

    init(_ value: Bool) {
        self._value = value
    }

    var value: Bool {
        get {
            lock.lock()
            defer { lock.unlock() }
            return _value
        }
        set {
            lock.lock()
            defer { lock.unlock() }
            _value = newValue
        }
    }
}

public struct ProcessError: LocalizedError, Equatable {
    public let message: String
    public var errorDescription: String? { message }

    public init(_ message: String) {
        self.message = message
    }
}

public enum ProcessRunner {
    public static let defaultPath = "/nix/var/nix/profiles/default/bin:/run/current-system/sw/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"

    public static func shellEscape(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    public static func appleScriptEscape(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
    }

    public static func runStreaming(
        executable: String,
        arguments: [String],
        workingDirectory: URL? = nil,
        environment: [String: String]? = nil,
        log: @escaping (String) -> Void
    ) throws -> Int32 {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        if let workingDirectory {
            process.currentDirectoryURL = workingDirectory
        }
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = defaultPath
        if let environment {
            for (k, v) in environment {
                env[k] = v
            }
        }
        process.environment = env

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe

        pipe.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            guard !data.isEmpty, let text = String(data: data, encoding: .utf8) else { return }
            for line in text.split(separator: "\n", omittingEmptySubsequences: false) where !line.isEmpty {
                log(String(line))
            }
        }

        try process.run()
        process.waitUntilExit()
        pipe.fileHandleForReading.readabilityHandler = nil
        return process.terminationStatus
    }

    public static func runCapturingOutput(
        executable: String,
        arguments: [String],
        workingDirectory: URL? = nil,
        environment: [String: String]? = nil
    ) throws -> (exitCode: Int32, stdout: String, stderr: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        if let workingDirectory {
            process.currentDirectoryURL = workingDirectory
        }
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = defaultPath
        if let environment {
            for (k, v) in environment {
                env[k] = v
            }
        }
        process.environment = env

        let outPipe = Pipe()
        let errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe

        try process.run()

        // Read both pipes concurrently to avoid pipe-buffer deadlocks on large outputs
        let group = DispatchGroup()
        var outData = Data()
        var errData = Data()

        group.enter()
        DispatchQueue.global(qos: .userInitiated).async {
            outData = outPipe.fileHandleForReading.readDataToEndOfFile()
            group.leave()
        }

        group.enter()
        DispatchQueue.global(qos: .userInitiated).async {
            errData = errPipe.fileHandleForReading.readDataToEndOfFile()
            group.leave()
        }

        group.wait()
        process.waitUntilExit()

        let stdout = String(data: outData, encoding: .utf8) ?? ""
        let stderr = String(data: errData, encoding: .utf8) ?? ""
        return (process.terminationStatus, stdout, stderr)
    }

    /// Runs a shell command with macOS administrator privileges via AppleScript,
    /// triggering the native Touch ID / password dialog while streaming output live.
    public static func runPrivilegedShell(
        command: String,
        log: @escaping (String) -> Void
    ) throws {
        let fm = FileManager.default
        let logFileURL = fm.temporaryDirectory.appendingPathComponent("nix-app-store-priv-\(UUID().uuidString).log")
        fm.createFile(atPath: logFileURL.path, contents: nil)
        defer { try? fm.removeItem(at: logFileURL) }

        let escapedLogPath = shellEscape(logFileURL.path)
        let wrappedCommand = "export PATH=\(shellEscape(defaultPath)); { \(command); } > \(escapedLogPath) 2>&1"
        let appleScript = "do shell script \"\(appleScriptEscape(wrappedCommand))\" with administrator privileges"

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", appleScript]

        let errPipe = Pipe()
        process.standardError = errPipe

        let tailHandle = try FileHandle(forReadingFrom: logFileURL)
        let keepTailing = AtomicFlag(true)
        let tailQueue = DispatchQueue(label: "dev.osbyrne.nix-app-store.log-tail")
        let tailGroup = DispatchGroup()
        tailGroup.enter()

        tailQueue.async {
            defer {
                try? tailHandle.close()
                tailGroup.leave()
            }
            var buffer = Data()
            while keepTailing.value {
                let chunk = tailHandle.availableData
                if !chunk.isEmpty {
                    buffer.append(chunk)
                    while let newlineRange = buffer.firstRange(of: Data([0x0A])) {
                        let lineData = buffer.subdata(in: buffer.startIndex..<newlineRange.lowerBound)
                        buffer.removeSubrange(buffer.startIndex...newlineRange.lowerBound)
                        if let line = String(data: lineData, encoding: .utf8), !line.isEmpty {
                            log(line)
                        }
                    }
                } else {
                    Thread.sleep(forTimeInterval: 0.15)
                }
            }
            let finalChunk = tailHandle.readDataToEndOfFile()
            if !finalChunk.isEmpty {
                buffer.append(finalChunk)
            }
            if !buffer.isEmpty, let remaining = String(data: buffer, encoding: .utf8) {
                for line in remaining.split(separator: "\n") where !line.isEmpty {
                    log(String(line))
                }
            }
        }

        try process.run()
        process.waitUntilExit()

        keepTailing.value = false
        tailGroup.wait()

        let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
        let errText = String(data: errData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        guard process.terminationStatus == 0 else {
            if errText.contains("-128") || errText.localizedCaseInsensitiveContains("User canceled") {
                throw ProcessError("Operation canceled at Touch ID / administrator prompt.")
            }
            let detail = errText.isEmpty ? "exit code \(process.terminationStatus)" : errText
            throw ProcessError("Administrator command failed: \(detail)")
        }
    }
}
