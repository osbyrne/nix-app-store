import Foundation

public struct AppConfig: Codable, Equatable, Sendable {
    public var flakePath: String
    public var hostName: String
    public var nixBin: String
    public var darwinRebuildBin: String
    public var allowUnfree: Bool
    public var updateCheckIntervalSeconds: Int

    public init(
        flakePath: String,
        hostName: String,
        nixBin: String = "/nix/var/nix/profiles/default/bin/nix",
        darwinRebuildBin: String = "/run/current-system/sw/bin/darwin-rebuild",
        allowUnfree: Bool = true,
        updateCheckIntervalSeconds: Int = 86400
    ) {
        self.flakePath = flakePath
        self.hostName = hostName
        self.nixBin = nixBin
        self.darwinRebuildBin = darwinRebuildBin
        self.allowUnfree = allowUnfree
        self.updateCheckIntervalSeconds = updateCheckIntervalSeconds
    }

    public static var defaultStorePath: String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return "\(home)/.config/nix-app-store"
    }

    public static var defaultHostName: String {
        let raw = ProcessInfo.processInfo.hostName
            .components(separatedBy: ".")
            .first ?? Host.current().localizedName?.components(separatedBy: ".").first ?? "mac"
        let cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? "mac" : cleaned
    }

    public var flakeDirectoryURL: URL {
        URL(fileURLWithPath: flakePath, isDirectory: true)
    }

    public var flakeFileURL: URL {
        flakeDirectoryURL.appendingPathComponent("flake.nix")
    }

    public var manifestFileURL: URL {
        flakeDirectoryURL.appendingPathComponent("apps.json")
    }

    public var flakeLockURL: URL {
        flakeDirectoryURL.appendingPathComponent("flake.lock")
    }

    public static func load() -> AppConfig {
        let env = ProcessInfo.processInfo.environment
        let defaults = UserDefaults.standard

        let flakePath = env["NIX_APP_STORE_FLAKE_PATH"]
            ?? env["NIX_STORE_FLAKE_PATH"]
            ?? env["NIX_UPDATER_FLAKE_PATH"]
            ?? defaults.string(forKey: "nixAppStore.flakePath")
            ?? defaultStorePath

        let hostName = env["NIX_APP_STORE_HOST"]
            ?? env["NIX_STORE_HOST"]
            ?? env["NIX_UPDATER_HOST"]
            ?? defaults.string(forKey: "nixAppStore.hostName")
            ?? defaultHostName

        let nixBin = env["NIX_APP_STORE_NIX_BIN"]
            ?? env["NIX_STORE_NIX_BIN"]
            ?? defaults.string(forKey: "nixAppStore.nixBin")
            ?? "/nix/var/nix/profiles/default/bin/nix"

        let darwinRebuildBin = env["NIX_APP_STORE_DARWIN_REBUILD_BIN"]
            ?? env["NIX_STORE_DARWIN_REBUILD_BIN"]
            ?? defaults.string(forKey: "nixAppStore.darwinRebuildBin")
            ?? "/run/current-system/sw/bin/darwin-rebuild"

        let allowUnfree: Bool
        if defaults.object(forKey: "nixAppStore.allowUnfree") != nil {
            allowUnfree = defaults.bool(forKey: "nixAppStore.allowUnfree")
        } else {
            allowUnfree = true
        }

        let interval = defaults.integer(forKey: "nixAppStore.updateCheckIntervalSeconds")
        let resolvedInterval = interval > 0 ? interval : 86400

        return AppConfig(
            flakePath: flakePath,
            hostName: hostName,
            nixBin: nixBin,
            darwinRebuildBin: darwinRebuildBin,
            allowUnfree: allowUnfree,
            updateCheckIntervalSeconds: resolvedInterval
        )
    }

    public func save() {
        let defaults = UserDefaults.standard
        defaults.set(flakePath, forKey: "nixAppStore.flakePath")
        defaults.set(hostName, forKey: "nixAppStore.hostName")
        defaults.set(nixBin, forKey: "nixAppStore.nixBin")
        defaults.set(darwinRebuildBin, forKey: "nixAppStore.darwinRebuildBin")
        defaults.set(allowUnfree, forKey: "nixAppStore.allowUnfree")
        defaults.set(updateCheckIntervalSeconds, forKey: "nixAppStore.updateCheckIntervalSeconds")
    }
}
