import Foundation

public enum LaunchAgentManager {
    public static let label = "dev.osbyrne.nix-app-store.check"

    public static var userAgentPlistURL: URL {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return home
            .appendingPathComponent("Library", isDirectory: true)
            .appendingPathComponent("LaunchAgents", isDirectory: true)
            .appendingPathComponent("\(label).plist")
    }

    public static var darwinModuleAgentPlistURL: URL {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return home
            .appendingPathComponent("Library", isDirectory: true)
            .appendingPathComponent("LaunchAgents", isDirectory: true)
            .appendingPathComponent("org.nixos.nix-app-store-check.plist")
    }

    public static func isInstalled() -> Bool {
        let fm = FileManager.default
        return fm.fileExists(atPath: userAgentPlistURL.path)
            || fm.fileExists(atPath: darwinModuleAgentPlistURL.path)
    }

    public static func installUserAgent(
        executablePath: String,
        config: AppConfig,
        log: @escaping (String) -> Void
    ) throws {
        let fm = FileManager.default
        let agentsDir = userAgentPlistURL.deletingLastPathComponent()
        try fm.createDirectory(at: agentsDir, withIntermediateDirectories: true)

        let plist: [String: Any] = [
            "Label": label,
            "ProgramArguments": [executablePath, "--check"],
            "StartInterval": config.updateCheckIntervalSeconds,
            "RunAtLoad": false,
            "StandardOutPath": "/tmp/nix-app-store-check.out.log",
            "StandardErrorPath": "/tmp/nix-app-store-check.err.log",
            "EnvironmentVariables": [
                "NIX_APP_STORE_FLAKE_PATH": config.flakePath,
                "NIX_APP_STORE_HOST": config.hostName,
                "PATH": ProcessRunner.defaultPath
            ]
        ]

        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try data.write(to: userAgentPlistURL, options: .atomic)

        let uid = getuid()
        _ = try? ProcessRunner.runCapturingOutput(
            executable: "/bin/launchctl",
            arguments: ["bootout", "gui/\(uid)/\(label)"]
        )
        let bootstrap = try ProcessRunner.runCapturingOutput(
            executable: "/bin/launchctl",
            arguments: ["bootstrap", "gui/\(uid)", userAgentPlistURL.path]
        )
        if bootstrap.exitCode != 0 {
            log("launchctl bootstrap returned \(bootstrap.exitCode): \(bootstrap.stderr)")
        } else {
            log("Installed background update LaunchAgent (\(userAgentPlistURL.path)).")
        }
    }

    public static func removeUserAgent(log: @escaping (String) -> Void) throws {
        let uid = getuid()
        _ = try? ProcessRunner.runCapturingOutput(
            executable: "/bin/launchctl",
            arguments: ["bootout", "gui/\(uid)/\(label)"]
        )
        if FileManager.default.fileExists(atPath: userAgentPlistURL.path) {
            try FileManager.default.removeItem(at: userAgentPlistURL)
            log("Removed background update LaunchAgent.")
        }
    }
}
