import Foundation

public struct StoreUpdate: Decodable, Sendable {
    public enum Channel: String, Decodable, Sendable { case github, nix }

    public let channel: Channel
    public let current: String
    private let available: String?
    private let managed: Bool?
    private let input: String?

    public enum Action: Equatable, Sendable {
        case restart(String)
        case updateInput(String)
    }

    public var action: Action? {
        switch channel {
        case .github: return available.map(Action.restart)
        case .nix: return managed == true ? input.map(Action.updateInput) : nil
        }
    }

    public static func run(flake: String, approvedVersion: String? = nil) throws -> StoreUpdate {
        guard let helper = Bundle.main.url(forAuxiliaryExecutable: "mac-app-updater") else {
            throw ProcessError("This build does not include the app updater.")
        }
        var arguments = ["osbyrne/nix-app-store", "NixAppStore-{version}-universal.dmg", flake]
        if let version = approvedVersion {
            arguments += [version, String(ProcessInfo.processInfo.processIdentifier)]
        }
        let result = try ProcessRunner.runCapturingOutput(executable: helper.path, arguments: arguments)
        guard result.exitCode == 0 else {
            throw ProcessError(result.stderr.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        let status = try JSONDecoder().decode(StoreUpdate.self, from: Data(result.stdout.utf8))
        if let version = approvedVersion, status.action != .restart(version) {
            throw ProcessError("The release changed. Check again.")
        }
        return status
    }
}
