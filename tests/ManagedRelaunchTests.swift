import AppKit

// Run with swiftc macos/ManagedRelaunch.swift tests/ManagedRelaunchTests.swift -o /tmp/relaunch-tests
@main
struct ManagedRelaunchTests {
    @MainActor static func main() async throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let app = root.appendingPathComponent("Test application.app")
        let bin = app.appendingPathComponent("Contents/MacOS")
        try fm.createDirectory(at: bin, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }
        let id = "dev.osbyrne.test-" + UUID().uuidString
        let info: [String: Any] = ["CFBundleIdentifier": id, "CFBundleExecutable": "Probe",
                                   "CFBundlePackageType": "APPL", "LSUIElement": true]
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            .write(to: app.appendingPathComponent("Contents/Info.plist"))
        let source = root.appendingPathComponent("probe.swift")
        try """
            import AppKit
            let app = NSApplication.shared
            Timer.scheduledTimer(withTimeInterval: 30, repeats: false) { _ in NSApp.terminate(nil) }
            app.run()
            """.write(to: source, atomically: true, encoding: .utf8)
        let compiler = Process()
        compiler.executableURL = URL(fileURLWithPath: "/usr/bin/swiftc")
        compiler.arguments = [source.path, "-o", bin.appendingPathComponent("Probe").path]
        try compiler.run()
        compiler.waitUntilExit()
        precondition(compiler.terminationStatus == 0)
        let index = root.appendingPathComponent(".nix-app-store-managed.json")
        func track(_ path: String) throws {
            try JSONEncoder().encode([app.lastPathComponent: path]).write(to: index)
        }
        func snapshot() -> ManagedRelaunch? {
            ManagedRelaunch.capture(user: root).first { $0.before.identifier == id }
        }
        try track("/nix/store/previous")
        precondition(snapshot() == nil)
        let original = try await NSWorkspace.shared.openApplication(at: app, configuration: .init())
        defer {
            for probe in NSRunningApplication.runningApplications(withBundleIdentifier: id) { probe.terminate() }
        }
        try await Task.sleep(for: .seconds(1))
        guard let old = snapshot() else { fatalError("Missing running probe") }
        precondition(!old.changed)
        try track("/tmp/unmanaged")
        precondition(!old.changed && snapshot() == nil)
        try track("/nix/store/new")
        precondition(old.changed)
        await old.restart { print($0) }
        try await Task.sleep(for: .seconds(1))
        guard let reopened = snapshot() else { fatalError("Probe did not reopen") }
        precondition(original.isTerminated && original.processIdentifier != reopened.running.processIdentifier)
        precondition(!reopened.changed)
        try track("/nix/store/final")
        try reopened.scheduleStoreRestart()
        try await Task.sleep(for: .milliseconds(300))
        precondition(snapshot()?.running.processIdentifier == reopened.running.processIdentifier)
        precondition(reopened.running.terminate())
        for _ in 0..<100 {
            if let final = snapshot(), final.running.processIdentifier != reopened.running.processIdentifier {
                precondition(reopened.running.isTerminated)
                print("Verified managed restart and detached self-restart")
                return
            }
            try await Task.sleep(for: .milliseconds(100))
        }
        fatalError("Detached waiter did not reopen the probe")
    }
}
