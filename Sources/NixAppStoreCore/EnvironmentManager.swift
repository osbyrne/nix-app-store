import Foundation

public final class EnvironmentManager {
    public init() {}

    public static var currentArchitecture: String {
        #if arch(arm64)
        return "aarch64-darwin"
        #else
        return "x86_64-darwin"
        #endif
    }

    public static var currentUsername: String {
        NSUserName()
    }

    public func inspect(config: AppConfig) -> EnvironmentStatus {
        let fm = FileManager.default
        let nixExists = fm.isExecutableFile(atPath: config.nixBin)
            || fm.isExecutableFile(atPath: "/nix/var/nix/profiles/default/bin/nix")

        let isDeterminate = fm.fileExists(atPath: "/etc/nix/nix.custom.conf")
            || fm.fileExists(atPath: "/usr/local/bin/determinate-nixd")
            || fm.fileExists(atPath: "/nix/determinate-nixd")

        var nixVersion: String?
        if nixExists {
            let bin = fm.isExecutableFile(atPath: config.nixBin)
                ? config.nixBin
                : "/nix/var/nix/profiles/default/bin/nix"
            if let result = try? ProcessRunner.runCapturingOutput(executable: bin, arguments: ["--version"]),
               result.exitCode == 0 {
                nixVersion = result.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }

        let darwinExists = fm.isExecutableFile(atPath: config.darwinRebuildBin)
            || fm.isExecutableFile(atPath: "/run/current-system/sw/bin/darwin-rebuild")

        let flakeExists = fm.fileExists(atPath: config.flakeFileURL.path)
        let isManaged = flakeExists && StoreFlakeGenerator.isManagedStoreFlake(at: config.flakeFileURL)
        let manifestExists = fm.fileExists(atPath: config.manifestFileURL.path)

        let launchAgentInstalled = LaunchAgentManager.isInstalled()

        return EnvironmentStatus(
            nixInstalled: nixExists,
            isDeterminateNix: isDeterminate,
            nixVersion: nixVersion,
            darwinRebuildInstalled: darwinExists,
            flakeExists: flakeExists,
            isManagedStoreFlake: isManaged,
            manifestExists: manifestExists,
            launchAgentInstalled: launchAgentInstalled,
            architecture: Self.currentArchitecture,
            username: Self.currentUsername,
            hostName: config.hostName
        )
    }

    /// Installs Determinate Nix on macOS using the official Determinate Systems installer.
    public func installDeterminateNix(log: @escaping (String) -> Void) async throws {
        log("Starting Determinate Nix installation for macOS...")
        log("Requesting administrator authorization (Touch ID / password)...")

        let installCommand = "curl --proto '=https' --tlsv1.2 -sSf -L https://install.determinate.systems/nix | sh -s -- install --no-confirm"
        try ProcessRunner.runPrivilegedShell(command: installCommand, log: log)

        log("Determinate Nix installation finished.")
    }

    /// Creates the Nix App Store directory, apps.json manifest, and Determinate-compatible flake.nix
    /// without ever overwriting a non-managed dotfiles flake.nix.
    public func initializeStoreFlake(
        config: AppConfig,
        useDeterminateNix: Bool,
        log: @escaping (String) -> Void
    ) throws {
        let fm = FileManager.default
        let dir = config.flakeDirectoryURL
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)

        let manifestManager = StoreManifestManager(flakeDirectoryURL: dir)
        let manifest: StoreManifest
        if fm.fileExists(atPath: config.manifestFileURL.path) {
            manifest = manifestManager.loadManifest()
            log("Loaded existing manifest at \(config.manifestFileURL.path) (\(manifest.apps.count) apps).")
        } else {
            manifest = StoreManifest()
            try manifestManager.saveManifest(manifest)
            log("Created apps.json manifest at \(config.manifestFileURL.path).")
        }

        let flakeURL = config.flakeFileURL
        if fm.fileExists(atPath: flakeURL.path) && !StoreFlakeGenerator.isManagedStoreFlake(at: flakeURL) {
            log("Existing custom flake.nix detected at \(flakeURL.path); preserving it untouched.")
            return
        }

        let params = StoreFlakeParameters(
            hostName: config.hostName,
            username: Self.currentUsername,
            architecture: Self.currentArchitecture,
            allowUnfree: config.allowUnfree,
            useDeterminateNix: useDeterminateNix
        )
        let content = StoreFlakeGenerator.generateFlakeNix(manifest: manifest, params: params)
        try content.write(to: flakeURL, atomically: true, encoding: .utf8)
        log("Generated Nix App Store flake.nix at \(flakeURL.path) (host: \(config.hostName), arch: \(Self.currentArchitecture)).")
    }

    /// Bootstraps nix-darwin on macOS using either existing `darwin-rebuild` or
    /// `nix run nix-darwin/master#darwin-rebuild -- switch --flake <path>#<host>`.
    public func bootstrapNixDarwin(
        config: AppConfig,
        log: @escaping (String) -> Void
    ) async throws {
        let status = inspect(config: config)
        guard status.nixInstalled else {
            throw ProcessError("Nix is not installed yet. Install Determinate Nix first.")
        }

        try initializeStoreFlake(
            config: config,
            useDeterminateNix: status.isDeterminateNix || true,
            log: log
        )

        let flakeRef = ProcessRunner.shellEscape("\(config.flakePath)#\(config.hostName)")
        let fm = FileManager.default
        let cmd: String

        if fm.isExecutableFile(atPath: config.darwinRebuildBin) {
            log("Running darwin-rebuild switch --flake \(config.flakePath)#\(config.hostName)...")
            cmd = "\(ProcessRunner.shellEscape(config.darwinRebuildBin)) switch --flake \(flakeRef)"
        } else {
            log("Bootstrapping nix-darwin for the first time via nix run nix-darwin/master#darwin-rebuild...")
            let nixBin = fm.isExecutableFile(atPath: config.nixBin)
                ? config.nixBin
                : "/nix/var/nix/profiles/default/bin/nix"
            cmd = "\(ProcessRunner.shellEscape(nixBin)) --extra-experimental-features 'nix-command flakes' run nix-darwin/master#darwin-rebuild -- switch --flake \(flakeRef)"
        }

        log("Requesting Touch ID / administrator authorization...")
        try ProcessRunner.runPrivilegedShell(command: cmd, log: log)
        log("nix-darwin bootstrap complete.")
    }
}
