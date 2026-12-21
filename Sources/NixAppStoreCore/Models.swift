import Foundation

public enum StoreAppKind: String, Codable, Equatable, Hashable, Sendable {
    case nixpkgs
    case flake
}

public struct StoreAppEntry: Codable, Equatable, Hashable, Identifiable, Sendable {
    public let id: String
    public var name: String
    public let kind: StoreAppKind
    public let attr: String?
    public let flakeUrl: String?
    public let outputAttr: String?
    public let inputName: String?
    public var description: String?
    public let installedAt: Date

    public init(
        id: String,
        name: String,
        kind: StoreAppKind,
        attr: String? = nil,
        flakeUrl: String? = nil,
        outputAttr: String? = nil,
        inputName: String? = nil,
        description: String? = nil,
        installedAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.kind = kind
        self.attr = attr
        self.flakeUrl = flakeUrl
        self.outputAttr = outputAttr
        self.inputName = inputName
        self.description = description
        self.installedAt = installedAt
    }

    public var sourceSummary: String {
        switch kind {
        case .nixpkgs:
            return "nixpkgs#\(attr ?? name)"
        case .flake:
            let base = flakeUrl ?? "flake"
            let out = outputAttr ?? "default"
            return "\(base)#\(out)"
        }
    }

    public var effectivePackageKey: String {
        switch kind {
        case .nixpkgs:
            return attr?.components(separatedBy: ".").last ?? name
        case .flake:
            if let out = outputAttr, out != "default" {
                return out
            }
            return name
        }
    }
}

public struct StoreManifest: Codable, Equatable, Sendable {
    public var version: Int
    public var apps: [StoreAppEntry]

    public init(version: Int = 1, apps: [StoreAppEntry] = []) {
        self.version = version
        self.apps = apps
    }
}

public enum AppCategory: String, CaseIterable, Identifiable, Sendable {
    case all = "All"
    case productivity = "Productivity"
    case developer = "Developer Tools"
    case browsers = "Browsers"
    case communication = "Communication"
    case media = "Media & Design"
    case utilities = "Utilities"

    public var id: String { rawValue }

    public var symbolName: String {
        switch self {
        case .all: return "square.grid.2x2"
        case .productivity: return "bolt.fill"
        case .developer: return "chevron.left.forwardslash.chevron.right"
        case .browsers: return "globe"
        case .communication: return "bubble.left.and.bubble.right.fill"
        case .media: return "play.rectangle.fill"
        case .utilities: return "wrench.and.screwdriver.fill"
        }
    }
}

public struct CatalogApp: Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let attr: String
    public let summary: String
    public let category: AppCategory
    public let symbolName: String
    public let version: String?
    public let isFromLiveSearch: Bool

    public init(
        name: String,
        attr: String,
        summary: String,
        category: AppCategory,
        symbolName: String = "shippingbox.fill",
        version: String? = nil,
        isFromLiveSearch: Bool = false
    ) {
        self.id = attr
        self.name = name
        self.attr = attr
        self.summary = summary
        self.category = category
        self.symbolName = symbolName
        self.version = version
        self.isFromLiveSearch = isFromLiveSearch
    }
}

public struct AppUpdateItem: Codable, Equatable, Identifiable, Sendable {
    public var id: String { "\(source):\(pname)" }
    public let pname: String
    public let currentVersion: String
    public let availableVersion: String
    public let source: String // "system" or "home"
    public let isGUIApp: Bool
    public let appBundlePath: String?
    public let manifestEntryID: String?
    public let flakeInputName: String?

    public init(
        pname: String,
        currentVersion: String,
        availableVersion: String,
        source: String,
        isGUIApp: Bool,
        appBundlePath: String? = nil,
        manifestEntryID: String? = nil,
        flakeInputName: String? = nil
    ) {
        self.pname = pname
        self.currentVersion = currentVersion
        self.availableVersion = availableVersion
        self.source = source
        self.isGUIApp = isGUIApp
        self.appBundlePath = appBundlePath
        self.manifestEntryID = manifestEntryID
        self.flakeInputName = flakeInputName
    }

    public var hasUpdate: Bool {
        !availableVersion.isEmpty && currentVersion != availableVersion
    }
}

public struct CheckResult: Codable, Equatable, Sendable {
    public let checkedAt: Date
    public let items: [AppUpdateItem]
    public let flakeLockChanged: Bool

    public init(checkedAt: Date, items: [AppUpdateItem], flakeLockChanged: Bool) {
        self.checkedAt = checkedAt
        self.items = items
        self.flakeLockChanged = flakeLockChanged
    }

    public var updatesAvailable: [AppUpdateItem] {
        items.filter { $0.hasUpdate }
    }

    public var guiApps: [AppUpdateItem] {
        items.filter { $0.isGUIApp }
    }

    public var hasAnyUpdate: Bool {
        !updatesAvailable.isEmpty || flakeLockChanged
    }
}

public struct InstallRequest: Equatable, Identifiable, Sendable {
    public let id: UUID
    public let displayName: String
    public let kind: StoreAppKind
    public let nixpkgsAttr: String?
    public let flakeUrl: String?
    public let outputAttr: String?
    public let description: String?
    public let sourceURLString: String?

    public init(
        id: UUID = UUID(),
        displayName: String,
        kind: StoreAppKind,
        nixpkgsAttr: String? = nil,
        flakeUrl: String? = nil,
        outputAttr: String? = nil,
        description: String? = nil,
        sourceURLString: String? = nil
    ) {
        self.id = id
        self.displayName = displayName
        self.kind = kind
        self.nixpkgsAttr = nixpkgsAttr
        self.flakeUrl = flakeUrl
        self.outputAttr = outputAttr
        self.description = description
        self.sourceURLString = sourceURLString
    }

    public var isThirdPartyFlake: Bool {
        kind == .flake
    }

    public var targetSummary: String {
        switch kind {
        case .nixpkgs:
            return "nixpkgs#\(nixpkgsAttr ?? displayName)"
        case .flake:
            let base = flakeUrl ?? ""
            let out = outputAttr ?? "default"
            return "\(base)#\(out)"
        }
    }
}

public enum StoreDeepLink: Equatable, Sendable {
    case install(InstallRequest)
    case openUpdates
    case openInstalled
    case openSetup
    case search(String)
}

public struct EnvironmentStatus: Equatable, Sendable {
    public let nixInstalled: Bool
    public let isDeterminateNix: Bool
    public let nixVersion: String?
    public let darwinRebuildInstalled: Bool
    public let flakeExists: Bool
    public let isManagedStoreFlake: Bool
    public let manifestExists: Bool
    public let launchAgentInstalled: Bool
    public let architecture: String
    public let username: String
    public let hostName: String

    public init(
        nixInstalled: Bool,
        isDeterminateNix: Bool,
        nixVersion: String?,
        darwinRebuildInstalled: Bool,
        flakeExists: Bool,
        isManagedStoreFlake: Bool,
        manifestExists: Bool,
        launchAgentInstalled: Bool,
        architecture: String,
        username: String,
        hostName: String
    ) {
        self.nixInstalled = nixInstalled
        self.isDeterminateNix = isDeterminateNix
        self.nixVersion = nixVersion
        self.darwinRebuildInstalled = darwinRebuildInstalled
        self.flakeExists = flakeExists
        self.isManagedStoreFlake = isManagedStoreFlake
        self.manifestExists = manifestExists
        self.launchAgentInstalled = launchAgentInstalled
        self.architecture = architecture
        self.username = username
        self.hostName = hostName
    }

    public var isReady: Bool {
        nixInstalled && darwinRebuildInstalled && flakeExists
    }
}

public enum StorePhase: Equatable, Sendable {
    case idle
    case checking
    case installing(String)
    case removing(String)
    case updating(String)
    case bootstrapping(String)
    case succeeded(String)
    case failed(String)

    public var isBusy: Bool {
        switch self {
        case .checking, .installing, .removing, .updating, .bootstrapping:
            return true
        case .idle, .succeeded, .failed:
            return false
        }
    }
}
