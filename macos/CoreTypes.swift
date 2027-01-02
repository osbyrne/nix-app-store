import Foundation

extension Bundle {
    var appShortVersion: String {
        (object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? "0.0.0"
    }
}

struct AppConfig: Codable, Equatable {
    var flakePath: String = "~/.config/nix-app-store"
    var hostName: String = "mac"
    var nixBin: String = "/nix/var/nix/profiles/default/bin/nix"
    var darwinRebuildBin: String = "/run/current-system/sw/bin/darwin-rebuild"
    var updateCheckIntervalSeconds: Int = 86400

    var flakeDirectoryURL: URL {
        URL(fileURLWithPath: (flakePath as NSString).expandingTildeInPath, isDirectory: true)
    }
}

struct EnvironmentStatus: Codable, Equatable {
    var nixInstalled: Bool = false
    var isDeterminateNix: Bool = false
    var nixVersion: String = ""
    var darwinRebuildInstalled: Bool = false
    var flakeExists: Bool = false
    var isManagedStoreFlake: Bool = false
    var manifestExists: Bool = false
    var launchAgentInstalled: Bool = false
    var architecture: String = "aarch64-darwin"
    var username: String = ""
    var hostName: String = "mac"

    var isReady: Bool {
        nixInstalled && darwinRebuildInstalled && flakeExists
    }
}

enum StoreAppKind: String, Codable, CaseIterable, Identifiable {
    case githubRelease
    case flake
    case nixpkgs
    case directDmg

    var id: String { rawValue }
}

struct StoreAppEntry: Codable, Identifiable, Equatable {
    var id: String
    var name: String
    var kind: StoreAppKind
    var attr: String?
    var flakeUrl: String?
    var outputAttr: String?
    var inputName: String?
    var githubRepo: String?
    var releaseTag: String?
    var releaseVersion: String?
    var assetName: String?
    var assetUrl: String?
    var assetSha256: String?
    var description: String?
    var installedAt: String?

    var sourceSummary: String {
        switch kind {
        case .nixpkgs:
            return "nixpkgs#\(attr ?? name)"
        case .flake:
            let base = flakeUrl ?? "flake"
            let out = (outputAttr?.isEmpty == false) ? outputAttr! : "default"
            return "\(base)#\(out)"
        case .githubRelease:
            let repo = githubRepo ?? name
            if let ver = releaseVersion, !ver.isEmpty {
                return "github:\(repo)@\(ver)"
            }
            return "github:\(repo) (Release)"
        case .directDmg:
            let file = (assetName?.isEmpty == false) ? assetName! : name
            if let ver = releaseVersion, !ver.isEmpty {
                return "dmg:\(file)@\(ver)"
            }
            return "dmg:\(file)"
        }
    }

    var effectivePackageKey: String {
        switch kind {
        case .nixpkgs:
            let a = attr ?? name
            return a.components(separatedBy: ".").last ?? a
        case .flake:
            if let out = outputAttr, !out.isEmpty, out != "default" {
                return out
            }
            return name
        case .githubRelease, .directDmg:
            return name
        }
    }
}

struct StoreManifest: Codable, Equatable {
    var version: Int = 1
    var apps: [StoreAppEntry] = []
}

struct CatalogApp: Codable, Identifiable, Equatable {
    var id: String
    var attr: String
    var name: String
    var summary: String
    var category: String?
    var symbolName: String?
    var iconUrls: [String]?
    var version: String?
    var isFromLiveSearch: Bool?

    var resolvedSymbol: String {
        (symbolName?.isEmpty == false) ? symbolName! : "shippingbox.fill"
    }
}

enum ExternalSourceKind: String, Codable, CaseIterable, Identifiable {
    case nixBuild
    case flake

    var id: String { rawValue }
}

struct ExternalPackageSource: Codable, Identifiable, Equatable {
    var id: String
    var name: String
    var kind: ExternalSourceKind
    var sourcePath: String
    var outputAttr: String?
    var packageAttr: String?
    var profilePath: String?
    var updateCommand: String?
    var addedAt: String?

    var sourceSummary: String {
        switch kind {
        case .flake:
            let attr = (outputAttr?.isEmpty == false) ? outputAttr! : "default"
            return "\(sourcePath)#\(attr)"
        case .nixBuild:
            if let pkg = packageAttr, !pkg.isEmpty {
                return "\(sourcePath) → \(pkg)"
            }
            return sourcePath
        }
    }
}

struct ExternalSourceCatalog: Codable, Equatable {
    var version: Int = 1
    var sources: [ExternalPackageSource] = []
}

struct ExternalSourcePackage: Codable, Identifiable, Equatable {
    var sourceID: String
    var sourceName: String
    var pname: String
    var currentVersion: String
    var availableVersion: String
    var isInstalled: Bool

    var id: String { "\(sourceID):\(pname)" }

    var hasUpdate: Bool {
        isInstalled && !currentVersion.isEmpty && !availableVersion.isEmpty && currentVersion != availableVersion
    }
}

struct ExternalSourceCheckResult: Codable, Identifiable, Equatable {
    var checkedAt: String
    var sourceID: String
    var sourceName: String
    var packages: [ExternalSourcePackage]
    var errorMessage: String?

    var id: String { sourceID }

    var updatesAvailable: [ExternalSourcePackage] {
        packages.filter(\.hasUpdate)
    }

    var hasAnyUpdate: Bool {
        !updatesAvailable.isEmpty
    }
}

struct DuplicateAppInfo: Codable, Identifiable, Equatable {
    var manifestEntryID: String
    var appName: String
    var standalonePath: String
    var nixBundlePath: String
    var locationLabel: String

    var id: String { "\(manifestEntryID):\(standalonePath)" }
}

struct StandaloneAppCandidate: Codable, Identifiable, Equatable {
    var appName: String
    var bundlePath: String
    var locationLabel: String
    var catalogAttr: String
    var catalogName: String
    var summary: String

    var id: String { "\(catalogAttr):\(bundlePath)" }
}

struct HomebrewPackage: Codable, Identifiable, Equatable {
    var name: String
    var isCask: Bool
    var version: String
    var nixpkgsAttr: String
    var displayName: String
    var summary: String
    var alreadyInNix: Bool

    var id: String { "\(isCask ? "cask" : "formula"):\(name)" }

    var canMoveToNix: Bool {
        !nixpkgsAttr.isEmpty && !alreadyInNix
    }
}

struct HomebrewStatus: Codable, Equatable {
    var installed: Bool = false
    var brewBin: String = ""
    var prefix: String = ""
    var managedByNix: Bool = false
    var taps: [String] = []
    var packages: [HomebrewPackage] = []

    var migratablePackages: [HomebrewPackage] {
        packages.filter(\.canMoveToNix)
    }
}

struct BrewResolvePayload: Codable {
    var resolved: [InstallRequest]
    var unresolved: [String]
}

struct MoveToApplicationsRequest: Identifiable, Equatable {
    var entry: StoreAppEntry
    var bundlePath: String

    var id: String { entry.id }
}

struct AppUpdateItem: Codable, Identifiable, Equatable {
    var pname: String
    var currentVersion: String
    var availableVersion: String
    var source: String
    var isGUIApp: Bool
    var appBundlePath: String?
    var manifestEntryID: String?
    var flakeInputName: String?

    var id: String { "\(source):\(pname):\(manifestEntryID ?? "")" }

    var hasUpdate: Bool {
        !availableVersion.isEmpty && currentVersion != availableVersion
    }
}

struct FlakeInputUpdate: Codable, Identifiable, Equatable {
    var name: String
    var displayName: String?
    var inputPath: String
    var isDirect: Bool
    var changeKind: String
    var sourceType: String?
    var sourceLabel: String?
    var oldRev: String?
    var newRev: String?
    var oldNarHash: String?
    var newNarHash: String?
    var oldLastModified: UInt64?
    var newLastModified: UInt64?
    var compareUrl: String?

    var id: String { "\(inputPath):\(changeKind)" }

    var resolvedTitle: String {
        if let dn = displayName, !dn.isEmpty { return dn }
        return name
    }

    var shortOldVersion: String {
        Self.shortRevision(rev: oldRev, narHash: oldNarHash)
    }

    var shortNewVersion: String {
        Self.shortRevision(rev: newRev, narHash: newNarHash)
    }

    var oldCommitURL: URL? {
        commitURL(for: oldRev)
    }

    var newCommitURL: URL? {
        commitURL(for: newRev)
    }

    private func commitURL(for rawRev: String?) -> URL? {
        guard let rev = rawRev?.trimmingCharacters(in: .whitespacesAndNewlines),
              rev.count >= 7,
              rev.allSatisfy(\.isHexDigit) else {
            return nil
        }
        guard let (baseURL, commitSegment) = repositoryCommitBase() else {
            return nil
        }
        guard let url = URL(string: "\(baseURL)\(commitSegment)\(rev)"),
              let scheme = url.scheme?.lowercased(),
              scheme == "https" || scheme == "http" else {
            return nil
        }
        return url
    }

    private func repositoryCommitBase() -> (baseURL: String, commitSegment: String)? {
        if let raw = compareUrl?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty {
            let markers: [(needle: String, commitSegment: String)] = [
                ("/-/compare/", "/-/commit/"),
                ("/-/commit/", "/-/commit/"),
                ("/compare/", "/commit/"),
                ("/commit/", "/commit/"),
            ]
            for marker in markers {
                if let range = raw.range(of: marker.needle) {
                    return (String(raw[..<range.lowerBound]), marker.commitSegment)
                }
            }
            let stype = sourceType?.lowercased()
            let trimmed = raw.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            if stype == "github" {
                return (trimmed, "/commit/")
            }
            if stype == "gitlab" {
                return (trimmed, "/-/commit/")
            }
        }

        if sourceType?.lowercased() == "github",
           let label = sourceLabel?.trimmingCharacters(in: .whitespacesAndNewlines),
           !label.isEmpty {
            let path = label.hasPrefix("github:") ? String(label.dropFirst("github:".count)) : label
            let parts = path.split(separator: "/")
            if parts.count >= 2 {
                return ("https://github.com/\(parts[0])/\(parts[1])", "/commit/")
            }
        }
        return nil
    }

    var formattedDateTransition: String? {
        let oldStr = Self.formatEpoch(oldLastModified)
        let newStr = Self.formatEpoch(newLastModified)
        switch (oldStr, newStr) {
        case let (o?, n?) where o != n: return "\(o) → \(n)"
        case let (_, n?): return n
        case let (o?, nil): return o
        default: return nil
        }
    }

    private static func shortRevision(rev: String?, narHash: String?) -> String {
        if let r = rev, !r.isEmpty {
            return String(r.prefix(7))
        }
        if let h = narHash, !h.isEmpty {
            let cleaned = h.hasPrefix("sha256-") ? String(h.dropFirst(7)) : h
            return String(cleaned.prefix(8))
        }
        return ""
    }

    private static let dateFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateStyle = .medium
        df.timeStyle = .none
        return df
    }()

    private static func formatEpoch(_ ts: UInt64?) -> String? {
        guard let ts, ts > 0 else { return nil }
        return dateFormatter.string(from: Date(timeIntervalSince1970: TimeInterval(ts)))
    }
}

struct CheckResult: Codable, Equatable {
    var checkedAt: String
    var items: [AppUpdateItem]
    var flakeLockChanged: Bool
    var flakeInputUpdates: [FlakeInputUpdate]
    var externalSources: [ExternalSourceCheckResult]

    enum CodingKeys: String, CodingKey {
        case checkedAt, items, flakeLockChanged, flakeInputUpdates, externalSources
    }

    init(
        checkedAt: String,
        items: [AppUpdateItem],
        flakeLockChanged: Bool,
        flakeInputUpdates: [FlakeInputUpdate] = [],
        externalSources: [ExternalSourceCheckResult]
    ) {
        self.checkedAt = checkedAt
        self.items = items
        self.flakeLockChanged = flakeLockChanged
        self.flakeInputUpdates = flakeInputUpdates
        self.externalSources = externalSources
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        checkedAt = try c.decode(String.self, forKey: .checkedAt)
        items = try c.decodeIfPresent([AppUpdateItem].self, forKey: .items) ?? []
        flakeLockChanged = try c.decodeIfPresent(Bool.self, forKey: .flakeLockChanged) ?? false
        flakeInputUpdates = try c.decodeIfPresent([FlakeInputUpdate].self, forKey: .flakeInputUpdates) ?? []
        externalSources = try c.decodeIfPresent([ExternalSourceCheckResult].self, forKey: .externalSources) ?? []
    }

    var updatesAvailable: [AppUpdateItem] {
        items.filter(\.hasUpdate)
    }

    var externalUpdatesAvailable: [ExternalSourcePackage] {
        externalSources.flatMap(\.updatesAvailable)
    }

    var totalUpdateCount: Int {
        updatesAvailable.count + externalUpdatesAvailable.count
    }

    var hasAnyUpdate: Bool {
        totalUpdateCount > 0 || flakeLockChanged || !flakeInputUpdates.isEmpty
    }
}

struct InstallRequest: Codable, Identifiable, Equatable {
    var displayName: String
    var kind: StoreAppKind
    var targetSummary: String?
    var isThirdParty: Bool?
    var nixpkgsAttr: String?
    var flakeUrl: String?
    var outputAttr: String?
    var githubRepo: String?
    var assetName: String?
    var assetUrl: String?
    var assetSha256: String?
    var releaseVersion: String?
    var localDmgPath: String?
    var sourceDmgPath: String? = nil
    var description: String?
    var sourceUrl: String?

    var id: String {
        "\(kind.rawValue):\(nixpkgsAttr ?? flakeUrl ?? githubRepo ?? assetUrl ?? localDmgPath ?? displayName):\(outputAttr ?? "")"
    }

    var resolvedTargetSummary: String {
        if let s = targetSummary, !s.isEmpty { return s }
        switch kind {
        case .nixpkgs: return "nixpkgs#\(nixpkgsAttr ?? displayName)"
        case .flake: return "\(flakeUrl ?? "")#\(outputAttr ?? "default")"
        case .githubRelease: return "github:\(githubRepo ?? "") (Release)"
        case .directDmg: return assetUrl ?? assetName ?? displayName
        }
    }

    var resolvedIsThirdParty: Bool {
        isThirdParty ?? (kind == .flake || kind == .githubRelease || kind == .directDmg)
    }
}

struct ParsedDeepLinkPayload: Codable {
    var kind: String
    var request: InstallRequest?
    var query: String?
}

struct StoreUpdateReply: Codable {
    var channel: String?
    var current: String?
    var available: String?
    var managed: Bool?
    var input: String?
    var error: String?
}

enum StoreUpdateAction: Equatable {
    case restart(version: String)
    case updateInput(input: String)
}

struct StoreSelfUpdateState: Equatable {
    var current: String = Bundle.main.appShortVersion
    var channel: String = "github"
    var action: StoreUpdateAction? = nil
    var message: String = "Check for app updates"
    var checking: Bool = false
    var checked: Bool = false

    /// True only when the GitHub updater confirmed a newer release is ready to install.
    /// For Nix-managed installs, `.updateInput` only identifies the owning flake input;
    /// whether an update actually exists is determined by `CheckResult`.
    var hasPendingGithubUpdate: Bool {
        if case .restart(let version) = action, !version.isEmpty {
            return true
        }
        return false
    }
}

struct CoreStatePayload: Codable {
    var config: AppConfig
    var appVersion: String
    var envStatus: EnvironmentStatus
    var manifest: StoreManifest
    var externalCatalog: ExternalSourceCatalog
    var installedBundles: [String: String]
    var duplicates: [DuplicateAppInfo]?
    var migratableStandaloneApps: [StandaloneAppCandidate]?
    var homebrew: HomebrewStatus?
    var selfBundlePath: String
    var isNixManagedSelf: Bool
    var dotfilesSnippet: String
    var curatedApps: [CatalogApp]?
    var checkResult: CheckResult?
}

enum StorePhase: Equatable {
    case idle
    case checking
    case installing(String)
    case removing(String)
    case updating(String)
    case bootstrapping(String)
    case succeeded(String)
    case failed(String)

    var isBusy: Bool {
        switch self {
        case .checking, .installing, .removing, .updating, .bootstrapping:
            return true
        case .idle, .succeeded, .failed:
            return false
        }
    }
}

enum QueuedOperationKind: Equatable {
    case migrateStandalone(StandaloneAppCandidate)
    case migrateHomebrew(HomebrewPackage)
    case removeHomebrewPackage(HomebrewPackage)
    case adoptHomebrewInNix
    case uninstallHomebrew
    case install(InstallRequest)
    case remove(StoreAppEntry)
    case updateGithub(entryID: String, displayName: String)
    case updateInput(inputName: String, displayName: String, targetID: String, isStore: Bool)
    case updateExternal(ExternalPackageSource, removal: ToolRemoval? = nil)
    case updateAll
    case checkUpdates
    case trashDuplicate(DuplicateAppInfo)
    case trashAllDuplicates
    case moveToApplications(MoveToApplicationsRequest)
    case keepStandalone(DuplicateAppInfo)
    case installDeterminateNix
    case initFlake
    case bootstrapNixDarwin
}

struct QueuedOperation: Identifiable, Equatable {
    let id = UUID()
    let targetKey: String
    let title: String
    let shortLabel: String
    let kind: QueuedOperationKind
}

enum DetectedInputIntent: Equatable {
    case empty
    case dmgFile(URL)
    case deepLink(String)
    case githubRepo(String)
    case flakeRef(String)
    case brewFormula(String, [String], Bool)
    case search(String)
}

enum RelativeTimeFormatter {
    private static let isoWithFractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private static let isoStandard: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    private static let relative: RelativeDateTimeFormatter = {
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .full
        return f
    }()

    static func format(iso8601: String) -> String {
        let trimmed = iso8601.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "never" }
        guard let date = isoStandard.date(from: trimmed) ?? isoWithFractional.date(from: trimmed) else {
            return trimmed
        }
        let delta = Date().timeIntervalSince(date)
        if abs(delta) < 45 {
            return "just now"
        }
        return relative.localizedString(for: date, relativeTo: Date())
    }
}
