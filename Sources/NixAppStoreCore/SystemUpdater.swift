import Foundation

public struct SystemUpdaterError: LocalizedError {
    public let message: String
    public var errorDescription: String? { message }

    public init(message: String) {
        self.message = message
    }
}

public final class SystemUpdater {
    private let config: AppConfig

    public init(config: AppConfig) {
        self.config = config
    }

    /// Installs an app into apps.json, regenerates managed flake.nix if applicable,
    /// and switches nix-darwin. Automatically rolls back manifest/flake on error or cancel.
    public func installApp(
        _ request: InstallRequest,
        log: @escaping (String) -> Void
    ) async throws -> StoreAppEntry {
        let envManager = EnvironmentManager()
        let status = envManager.inspect(config: config)

        guard status.nixInstalled else {
            throw SystemUpdaterError(message: "Determinate Nix is not installed. Complete Setup first.")
        }

        if !status.flakeExists {
            try envManager.initializeStoreFlake(
                config: config,
                useDeterminateNix: status.isDeterminateNix || true,
                log: log
            )
        }

        let isManaged = StoreFlakeGenerator.isManagedStoreFlake(at: config.flakeFileURL)
        if !isManaged && request.kind == .flake {
            throw SystemUpdaterError(
                message: "Your flake at \(config.flakePath) is a custom dotfiles flake. Switch to a managed Nix App Store flake (~/.config/nix-app-store) in Setup to auto-add third-party flake inputs, or add \(request.targetSummary) to your dotfiles flake manually."
            )
        }

        let manifestManager = StoreManifestManager(flakeDirectoryURL: config.flakeDirectoryURL)
        let snapshot = try manifestManager.takeSnapshot()

        do {
            log("Adding \(request.displayName) (\(request.targetSummary)) to apps.json...")
            let (manifest, entry) = try manifestManager.addApp(from: request)

            if isManaged {
                try writeManagedFlake(manifest: manifest, isDeterminate: status.isDeterminateNix || true)
                log("Updated Nix App Store flake.nix.")
            }

            try applyConfiguration(refreshInputs: request.kind == .flake, log: log)
            log("Successfully installed \(entry.name).")
            return entry
        } catch {
            log("Rolling back apps.json, flake.nix and flake.lock after error...")
            manifestManager.restoreSnapshot(snapshot)
            throw error
        }
    }

    /// Removes an app from apps.json, regenerates managed flake.nix if applicable,
    /// and switches nix-darwin. Automatically rolls back on error or cancel.
    public func removeApp(
        id: String,
        log: @escaping (String) -> Void
    ) async throws -> StoreAppEntry {
        let envManager = EnvironmentManager()
        let status = envManager.inspect(config: config)
        let isManaged = StoreFlakeGenerator.isManagedStoreFlake(at: config.flakeFileURL)

        let manifestManager = StoreManifestManager(flakeDirectoryURL: config.flakeDirectoryURL)
        let snapshot = try manifestManager.takeSnapshot()

        do {
            let (manifest, removed) = try manifestManager.removeApp(id: id)
            log("Removed \(removed.name) from apps.json.")

            if isManaged {
                try writeManagedFlake(manifest: manifest, isDeterminate: status.isDeterminateNix || true)
                log("Updated Nix App Store flake.nix.")
            }

            try applyConfiguration(log: log)
            log("Successfully removed \(removed.name).")
            return removed
        } catch {
            log("Rolling back apps.json, flake.nix and flake.lock after error...")
            manifestManager.restoreSnapshot(snapshot)
            throw error
        }
    }

    private func prepareUpdate() throws {
        let manager = StoreManifestManager(flakeDirectoryURL: config.flakeDirectoryURL)
        try manager.prepareManagedLock()
        // Upgrade the resolver for users who installed before binary outputs were supported.
        if StoreFlakeGenerator.isManagedStoreFlake(at: config.flakeFileURL) {
            let manifest = try manager.readManifest()
            try writeManagedFlake(manifest: manifest, isDeterminate: true)
        }
    }

    public func runUpdateAll(log: @escaping (String) -> Void) async throws {
        log("Step 1/2: Running nix flake update in \(config.flakePath)...")
        try prepareUpdate()
        let flakeExit = try ProcessRunner.runStreaming(
            executable: config.nixBin,
            arguments: ["flake", "update"],
            workingDirectory: config.flakeDirectoryURL,
            log: log
        )
        guard flakeExit == 0 else {
            throw SystemUpdaterError(message: "nix flake update failed (exit code \(flakeExit))")
        }

        log("Step 2/2: Applying configuration...")
        try applyConfiguration(log: log)
        log("System update complete.")
    }

    /// Updates a single flake input (e.g. a custom app's flake input or `nixpkgs`) and switches.
    public func runUpdateInput(_ inputName: String, log: @escaping (String) -> Void) async throws {
        log("Step 1/2: Updating flake input '\(inputName)' in \(config.flakePath)...")
        try prepareUpdate()
        let flakeExit = try ProcessRunner.runStreaming(
            executable: config.nixBin,
            arguments: ["flake", "update", inputName],
            workingDirectory: config.flakeDirectoryURL,
            log: log
        )
        guard flakeExit == 0 else {
            throw SystemUpdaterError(message: "nix flake update \(inputName) failed (exit code \(flakeExit))")
        }

        log("Step 2/2: Applying configuration...")
        try applyConfiguration(log: log)
        log("Updated \(inputName) successfully.")
    }

    /// Regenerates the managed flake.nix (e.g. after changing settings like allowUnfree) and applies.
    public func syncManagedFlake(log: @escaping (String) -> Void) async throws {
        guard StoreFlakeGenerator.isManagedStoreFlake(at: config.flakeFileURL) else {
            throw SystemUpdaterError(message: "Flake at \(config.flakePath) is not managed by Nix App Store.")
        }
        let status = EnvironmentManager().inspect(config: config)
        let manifest = StoreManifestManager(flakeDirectoryURL: config.flakeDirectoryURL).loadManifest()
        try writeManagedFlake(manifest: manifest, isDeterminate: status.isDeterminateNix || true)
        log("Regenerated flake.nix; applying configuration...")
        try applyConfiguration(log: log)
        log("Configuration synced.")
    }

    private func writeManagedFlake(manifest: StoreManifest, isDeterminate: Bool) throws {
        let params = StoreFlakeParameters(
            hostName: config.hostName,
            username: EnvironmentManager.currentUsername,
            architecture: EnvironmentManager.currentArchitecture,
            allowUnfree: config.allowUnfree,
            useDeterminateNix: isDeterminate
        )
        let content = StoreFlakeGenerator.generateFlakeNix(manifest: manifest, params: params)
        try content.write(to: config.flakeFileURL, atomically: true, encoding: .utf8)
    }

    static var userProfile: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications/Nix App Store Apps")
    }

    func usesUserApplications(systemFlake: URL = URL(fileURLWithPath: "/etc/nix-darwin/flake.nix")) -> Bool {
        StoreFlakeGenerator.isManagedStoreFlake(at: config.flakeFileURL)
            && FileManager.default.fileExists(atPath: systemFlake.path)
            && systemFlake.resolvingSymlinksInPath() != config.flakeFileURL.resolvingSymlinksInPath()
    }

    private func lockInputs(refresh: Bool, log: @escaping (String) -> Void) throws {
        try StoreManifestManager(flakeDirectoryURL: config.flakeDirectoryURL).prepareManagedLock()
        log("Locking flake inputs...")
        let status = try ProcessRunner.runStreaming(
            executable: config.nixBin, arguments: ["flake", "lock"] + (refresh ? ["--refresh"] : []),
            workingDirectory: config.flakeDirectoryURL, log: log)
        guard status == 0 else { throw SystemUpdaterError(message: "Failed to lock flake inputs (exit \(status)).") }
    }

    func applyConfiguration(refreshInputs: Bool = false, log: @escaping (String) -> Void) throws {
        let fm = FileManager.default
        try lockInputs(refresh: refreshInputs, log: log)
        if usesUserApplications() {
            log("Installing apps for this user, preserving /etc/nix-darwin...")
            let link = Self.userProfile
            try fm.createDirectory(at: link.deletingLastPathComponent(), withIntermediateDirectories: true)
            let target = ".#darwinConfigurations.\(config.hostName).config.system.build.applications"
            let status = try ProcessRunner.runStreaming(
                executable: config.nixBin,
                arguments: ["build", "--no-update-lock-file", "--out-link", link.path, target],
                workingDirectory: config.flakeDirectoryURL, log: log)
            guard status == 0 else { throw SystemUpdaterError(message: "Application build failed (exit \(status)).") }
            return
        }
        let escapedFlakeRef = ProcessRunner.shellEscape("\(config.flakePath)#\(config.hostName)")

        let command: String
        if fm.isExecutableFile(atPath: config.darwinRebuildBin) {
            let escapedRebuild = ProcessRunner.shellEscape(config.darwinRebuildBin)
            command = "\(escapedRebuild) switch --no-update-lock-file --flake \(escapedFlakeRef)"
        } else {
            let escapedNix = ProcessRunner.shellEscape(config.nixBin)
            command = "\(escapedNix) --extra-experimental-features 'nix-command flakes' run nix-darwin/master#darwin-rebuild -- switch --no-update-lock-file --flake \(escapedFlakeRef)"
        }

        log("Requesting administrator authorization for darwin-rebuild switch...")
        try ProcessRunner.runPrivilegedShell(command: command, log: log)
    }
}
