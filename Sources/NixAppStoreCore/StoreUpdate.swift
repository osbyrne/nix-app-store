import MacAppUpdater

public typealias StoreUpdate = UpdateStatus

public extension UpdateStatus {
    static func run(flake: String, approvedVersion: String? = nil) throws -> UpdateStatus {
        try MacAppUpdater(
            repository: "osbyrne/nix-app-store",
            diskImage: "NixAppStore-{version}-universal.dmg",
            flakeDirectory: flake
        ).check(approvedVersion: approvedVersion)
    }
}
