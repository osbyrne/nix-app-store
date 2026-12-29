import Foundation

struct ToolRemoval: Identifiable, Equatable {
    let source: ExternalPackageSource
    let name: String
    var id: String { "\(source.id):\(name)" }

    var supported: Bool {
        source.kind == .nixBuild && ["", "paths"].contains(source.packageAttr ?? "")
            && (source.updateCommand ?? "").isEmpty && !(source.profilePath ?? "").isEmpty
            && name.range(of: #"^[a-zA-Z0-9._+\-]+$"#, options: .regularExpression) != nil
    }

    struct Edit {
        let file: URL
        let original: Data
        let replacement: Data

        func rollback() throws {
            guard try Data(contentsOf: file) == replacement else {
                throw Failure("Source changed during rebuild. Check \(file.path) before retrying.")
            }
            try original.write(to: file, options: .atomic)
        }
    }

    struct Failure: LocalizedError {
        let message: String
        init(_ message: String) { self.message = message }
        var errorDescription: String? { message }
    }

    // Filter the evaluated list because Nix attributes, aliases and output names can differ.
    func prepare(nix: String) throws -> Edit {
        let unsupported = Failure("Cannot safely remove \(name) automatically. Use Edit Nix File.")
        guard supported else { throw unsupported }
        var file = URL(fileURLWithPath: (source.sourcePath as NSString).expandingTildeInPath)
        if file.hasDirectoryPath { file.appendPathComponent("default.nix") }
        file = file.resolvingSymlinksInPath()
        let original = try Data(contentsOf: file)
        guard var text = String(data: original, encoding: .utf8) else { throw unsupported }
        let prefix = #"builtins.filter (p: !(builtins.elem (p.pname or (builtins.parseDrvName p.name).name) [ "#
        let assignment = try NSRegularExpression(pattern: #"(?m)^[ \t]*paths\s*=\s*((?:with\s+[a-zA-Z0-9._-]+;\s*)?[^;]+);"#)
        let matches = assignment.matches(in: text, range: NSRange(text.startIndex..., in: text))
        guard matches.count == 1, let range = Range(matches[0].range(at: 1), in: text) else {
            throw unsupported
        }
        let paths = String(text[range])
        let item = "\"\(name)\" "
        if paths.hasPrefix(prefix) {
            text.replaceSubrange(range, with: prefix + item + paths.dropFirst(prefix.count))
        } else {
            text.replaceSubrange(range, with: prefix + item + "])) (\(paths))")
        }

        // Evaluate beside the original so relative imports resolve identically.
        let candidate = file.deletingLastPathComponent().appendingPathComponent(".\(UUID()).nix")
        let replacement = Data(text.utf8)
        try replacement.write(to: candidate, options: .withoutOverwriting)
        defer { try? FileManager.default.removeItem(at: candidate) }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: nix)
        process.environment = ProcessInfo.processInfo.environment.merging([
            "NAS_ORIGINAL": file.path, "NAS_CANDIDATE": candidate.path
        ]) { _, new in new }
        process.arguments = ["--extra-experimental-features", "nix-command", "eval", "--impure", "--expr", """
        let
          load = key: let v = import (builtins.toPath (builtins.getEnv key));
                      in (if builtins.isFunction v then v {} else v).paths;
          before = load "NAS_ORIGINAL";
          after = load "NAS_CANDIDATE";
          expected = builtins.filter (p: (p.pname or (builtins.parseDrvName p.name).name) != "\(name)") before;
        in assert builtins.length expected < builtins.length before;
           assert map toString expected == map toString after; true
        """]
        process.standardOutput = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0, try Data(contentsOf: file) == original else {
            throw unsupported
        }
        try replacement.write(to: file, options: .atomic)
        return Edit(file: file, original: original, replacement: replacement)
    }
}
