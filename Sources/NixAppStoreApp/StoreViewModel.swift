import AppKit
import Foundation
import NixAppStoreCore
import SwiftUI

enum StoreSidebarTab: String, CaseIterable, Identifiable {
    case discover = "Discover"
    case installed = "Installed"
    case updates = "Updates"
    case setup = "Setup & System"

    var id: String { rawValue }

    var symbolName: String {
        switch self {
        case .discover: return "sparkles"
        case .installed: return "square.stack.3d.up.fill"
        case .updates: return "arrow.down.circle.fill"
        case .setup: return "gearshape.2.fill"
        }
    }
}

@MainActor
final class StoreViewModel: ObservableObject {
    @Published var selectedTab: StoreSidebarTab = .discover
    @Published var config: AppConfig
    @Published var envStatus: EnvironmentStatus
    @Published var manifest: StoreManifest
    @Published private(set) var storeUpdate: StoreUpdate?
    @Published private(set) var checkingStore = false
    @Published private(set) var storeMessage = "Check for app updates"
    @Published var checkResult: CheckResult?
    @Published var installedBundles: [String: String] = [:]

    @Published var phase: StorePhase = .idle
    @Published var logs: [String] = []
    @Published var showLogs: Bool = false

    // Discover & search state
    @Published var searchQuery: String = ""
    @Published var selectedCategory: AppCategory = .all
    @Published var liveSearchResults: [CatalogApp] = []
    @Published var isSearchingNixpkgs: Bool = false
    @Published var searchError: String?

    // Modals & deep link state
    @Published var pendingInstallRequest: InstallRequest?
    @Published var pendingRemovalEntry: StoreAppEntry?
    @Published var showCustomFlakeSheet: Bool = false
    @Published var deepLinkError: String?

    private let envManager = EnvironmentManager()
    private var activeTask: Task<Void, Never>?
    private var searchTask: Task<Void, Never>?

    init() {
        let loadedConfig = AppConfig.load()
        self.config = loadedConfig
        self.envStatus = envManager.inspect(config: loadedConfig)
        self.manifest = StoreManifestManager(flakeDirectoryURL: loadedConfig.flakeDirectoryURL).loadManifest()
        self.checkResult = UpdateChecker.loadCachedResult()
        self.installedBundles = UpdateChecker(config: loadedConfig).discoverInstalledGUIAppBundles()

        // Guide first-time users directly to Setup if Nix or nix-darwin is missing
        if !self.envStatus.nixInstalled || !self.envStatus.darwinRebuildInstalled {
            self.selectedTab = .setup
        }
    }

    var isBusy: Bool {
        phase.isBusy
    }

    var updatesCount: Int {
        checkResult?.updatesAvailable.count ?? 0
    }

    var filteredCuratedApps: [CatalogApp] {
        AppCatalog.filteredCurated(category: selectedCategory, query: searchQuery)
    }

    func appendLog(_ line: String) {
        let timestamp = Self.timeFormatter.string(from: Date())
        logs.append("[\(timestamp)] \(line)")
        if logs.count > 1500 {
            logs.removeFirst(logs.count - 1500)
        }
    }

    func clearLogs() {
        logs.removeAll()
    }

    func refreshLocalState() {
        envStatus = envManager.inspect(config: config)
        manifest = StoreManifestManager(flakeDirectoryURL: config.flakeDirectoryURL).loadManifest()
        installedBundles = UpdateChecker(config: config).discoverInstalledGUIAppBundles()
    }

    func saveConfig(_ updated: AppConfig) {
        storeUpdate = nil
        storeMessage = "Check for app updates"
        config = updated
        config.save()
        refreshLocalState()
        appendLog("Saved configuration (flake: \(config.flakePath), host: \(config.hostName)).")
    }

    func isInstalled(attr: String) -> Bool {
        if manifest.apps.contains(where: { $0.kind == .nixpkgs && $0.attr == attr }) {
            return true
        }
        let leaf = attr.components(separatedBy: ".").last?.lowercased() ?? attr.lowercased()
        if let items = checkResult?.items {
            return items.contains { item in
                item.pname.lowercased() == leaf || item.pname.lowercased() == attr.lowercased()
            }
        }
        return false
    }

    func bundlePath(forAttr attr: String, name: String? = nil) -> String? {
        let leaf = attr.components(separatedBy: ".").last ?? attr
        let stripped = leaf
            .replacingOccurrences(of: "-bin", with: "")
            .replacingOccurrences(of: "-desktop", with: "")
            .replacingOccurrences(of: "-macos", with: "")

        let candidates = [
            attr,
            attr.lowercased(),
            leaf,
            leaf.lowercased(),
            stripped,
            stripped.lowercased(),
            name?.lowercased() ?? ""
        ].filter { !$0.isEmpty }

        for key in candidates {
            if let path = installedBundles[key] {
                return path
            }
        }
        return nil
    }

    func openApp(at bundlePath: String) {
        let url = URL(fileURLWithPath: bundlePath)
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration()) { _, error in
            if let error {
                Task { @MainActor in
                    self.appendLog("Failed to launch \(bundlePath): \(error.localizedDescription)")
                }
            }
        }
    }

    // MARK: - Protocol Handler (nix-app-store://)

    func handleIncomingURL(_ url: URL) {
        appendLog("Received deep link: \(url.absoluteString)")
        do {
            let link = try URLSchemeHandler.parse(url)
            switch link {
            case .install(let request):
                pendingInstallRequest = request
            case .openUpdates:
                selectedTab = .updates
            case .openInstalled:
                selectedTab = .installed
            case .openSetup:
                selectedTab = .setup
            case .search(let query):
                selectedTab = .discover
                searchQuery = query
                if !query.isEmpty {
                    searchNixpkgsNow()
                }
            }
        } catch {
            deepLinkError = error.localizedDescription
            appendLog("Rejected deep link: \(error.localizedDescription)")
        }
    }

    // MARK: - Discover / Live nixpkgs Search

    func searchNixpkgsNow() {
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else {
            liveSearchResults = []
            searchError = nil
            return
        }
        guard envStatus.nixInstalled else {
            searchError = "Install Determinate Nix in Setup & System to search all of nixpkgs."
            return
        }

        searchTask?.cancel()
        isSearchingNixpkgs = true
        searchError = nil
        let currentConfig = config

        searchTask = Task {
            do {
                let results = try await Task.detached(priority: .userInitiated) {
                    try await AppCatalog.searchNixpkgs(query: query, config: currentConfig)
                }.value
                guard !Task.isCancelled else { return }
                self.liveSearchResults = results
                self.isSearchingNixpkgs = false
                if results.isEmpty {
                    self.searchError = "No nixpkgs packages matched \"\(query)\"."
                }
            } catch {
                guard !Task.isCancelled else { return }
                self.isSearchingNixpkgs = false
                self.searchError = error.localizedDescription
            }
        }
    }

    // MARK: - Install / Remove / Update Operations

    func promptInstall(catalogApp: CatalogApp) {
        pendingInstallRequest = InstallRequest(
            displayName: catalogApp.name,
            kind: .nixpkgs,
            nixpkgsAttr: catalogApp.attr,
            description: catalogApp.summary
        )
    }

    func confirmInstall(_ request: InstallRequest) {
        guard !isBusy else { return }
        pendingInstallRequest = nil
        phase = .installing(request.displayName)
        showLogs = true
        logs.removeAll()
        appendLog("Installing \(request.displayName) (\(request.targetSummary))...")

        let currentConfig = config
        activeTask = Task {
            let updater = SystemUpdater(config: currentConfig)
            do {
                let entry = try await Task.detached(priority: .userInitiated) {
                    try await updater.installApp(request) { line in
                        Task { @MainActor in
                            self.appendLog(line)
                        }
                    }
                }.value

                self.refreshLocalState()
                self.phase = .succeeded("\(entry.name) has been installed.")
                await NotificationManager.shared.notifyOperationFinished(
                    title: "Installed \(entry.name)",
                    message: "\(entry.name) is now ready in your Applications."
                )
            } catch {
                let msg = error.localizedDescription
                self.refreshLocalState()
                self.phase = .failed(msg)
                self.appendLog("Install failed: \(msg)")
            }
        }
    }

    func confirmRemove(_ entry: StoreAppEntry) {
        guard !isBusy else { return }
        pendingRemovalEntry = nil
        phase = .removing(entry.name)
        showLogs = true
        logs.removeAll()
        appendLog("Removing \(entry.name)...")

        let currentConfig = config
        activeTask = Task {
            let updater = SystemUpdater(config: currentConfig)
            do {
                let removed = try await Task.detached(priority: .userInitiated) {
                    try await updater.removeApp(id: entry.id) { line in
                        Task { @MainActor in
                            self.appendLog(line)
                        }
                    }
                }.value

                self.refreshLocalState()
                self.phase = .succeeded("\(removed.name) has been removed.")
                await NotificationManager.shared.notifyOperationFinished(
                    title: "Removed \(removed.name)",
                    message: "\(removed.name) was removed from your nix-darwin system."
                )
            } catch {
                let msg = error.localizedDescription
                self.refreshLocalState()
                self.phase = .failed(msg)
                self.appendLog("Remove failed: \(msg)")
            }
        }
    }

    func checkStoreUpdate() {
        guard !checkingStore, !isBusy else { return }
        let flake = config.flakePath
        checkingStore = true
        storeUpdate = nil
        storeMessage = "Checking for app updates…"
        Task {
            defer { checkingStore = false }
            do {
                let status = try await Task.detached {
                    try StoreUpdate.run(flake: flake)
                }.value
                guard config.flakePath == flake else {
                    storeMessage = "Configuration changed. Check again."
                    return
                }
                storeUpdate = status
                switch status.action {
                case .restart(let version):
                    storeMessage = "\(status.current) → \(version) from GitHub"
                case .updateInput(let input):
                    storeMessage = "\(status.current) · Managed by Nix (\(input))"
                case nil:
                    storeMessage = status.channel == .github
                        ? "\(status.current) · Up to date"
                        : "\(status.current) · Update through the owning Nix profile or flake."
                }
            } catch {
                storeMessage = error.localizedDescription
            }
        }
    }

    func applyStoreUpdate() {
        guard !isBusy, let action = storeUpdate?.action else { return }
        switch action {
        case .updateInput(let input):
            updateSingleInput(input, displayName: "Nix App Store", isStore: true)
        case .restart(let version):
            phase = .updating("Nix App Store")
            storeMessage = "Downloading and verifying \(version)…"
            let flake = config.flakePath
            activeTask = Task {
                do {
                    _ = try await Task.detached {
                        try StoreUpdate.run(flake: flake, approvedVersion: version)
                    }.value
                    NSApp.terminate(nil)
                } catch {
                    storeMessage = error.localizedDescription
                    phase = .failed(storeMessage)
                }
            }
        }
    }

    func checkForUpdates() {
        guard !isBusy else { return }
        checkStoreUpdate()
        phase = .checking
        logs.removeAll()
        appendLog("Checking for updates in \(config.flakePath)...")

        let currentConfig = config
        activeTask = Task {
            let checker = UpdateChecker(config: currentConfig)
            do {
                let result = try await Task.detached(priority: .userInitiated) {
                    try await checker.checkForUpdates { line in
                        Task { @MainActor in
                            self.appendLog(line)
                        }
                    }
                }.value

                self.checkResult = result
                self.refreshLocalState()
                self.phase = .idle
                if result.hasAnyUpdate {
                    self.appendLog("Found \(result.updatesAvailable.count) package update(s).")
                } else {
                    self.appendLog("Everything is up to date.")
                }
            } catch {
                self.phase = .failed(error.localizedDescription)
                self.appendLog("Check failed: \(error.localizedDescription)")
                self.showLogs = true
            }
        }
    }

    func updateAll() {
        guard !isBusy else { return }
        phase = .updating("all apps")
        showLogs = true
        logs.removeAll()
        appendLog("Starting Update All...")

        let currentConfig = config
        activeTask = Task {
            let updater = SystemUpdater(config: currentConfig)
            do {
                try await Task.detached(priority: .userInitiated) {
                    try await updater.runUpdateAll { line in
                        Task { @MainActor in
                            self.appendLog(line)
                        }
                    }
                }.value

                self.phase = .succeeded("All Nix apps and system configuration are up to date.")
                await NotificationManager.shared.notifyOperationFinished(
                    title: "Nix App Store update complete",
                    message: "Your Nix apps and nix-darwin system are up to date."
                )

                // Quietly refresh cached update status
                let checker = UpdateChecker(config: currentConfig)
                if let refreshed = try? await Task.detached(priority: .utility, operation: {
                    try await checker.checkForUpdates(log: { _ in })
                }).value {
                    self.checkResult = refreshed
                }
                self.refreshLocalState()
            } catch {
                let msg = error.localizedDescription
                self.phase = .failed(msg)
                self.appendLog("Update failed: \(msg)")
                await NotificationManager.shared.notifyOperationFinished(
                    title: "Nix App Store update failed",
                    message: msg
                )
            }
        }
    }

    func updateSingleInput(_ inputName: String, displayName: String, isStore: Bool = false) {
        guard !isBusy else { return }
        phase = .updating(displayName)
        showLogs = true
        logs.removeAll()
        appendLog("Updating \(displayName) (input: \(inputName))...")

        let currentConfig = config
        activeTask = Task {
            let updater = SystemUpdater(config: currentConfig)
            do {
                try await Task.detached(priority: .userInitiated) {
                    try await updater.runUpdateInput(inputName) { line in
                        Task { @MainActor in
                            self.appendLog(line)
                        }
                    }
                }.value

                if isStore {
                    self.storeUpdate = nil
                    self.storeMessage = "Nix configuration applied. Reopen the store from Nix Apps."
                }
                self.phase = .succeeded("\(displayName) has been updated.")
                let checker = UpdateChecker(config: currentConfig)
                if let refreshed = try? await Task.detached(priority: .utility, operation: {
                    try await checker.checkForUpdates(log: { _ in })
                }).value {
                    self.checkResult = refreshed
                }
                self.refreshLocalState()
            } catch {
                let msg = error.localizedDescription
                self.phase = .failed(msg)
                self.appendLog("Update failed: \(msg)")
            }
        }
    }

    // MARK: - Onboarding / Bootstrap

    func installDeterminateNix() {
        guard !isBusy else { return }
        phase = .bootstrapping("Determinate Nix")
        showLogs = true
        logs.removeAll()

        let manager = envManager
        activeTask = Task {
            do {
                try await Task.detached(priority: .userInitiated) {
                    try await manager.installDeterminateNix { line in
                        Task { @MainActor in
                            self.appendLog(line)
                        }
                    }
                }.value
                self.refreshLocalState()
                self.phase = .succeeded("Determinate Nix installed successfully.")
            } catch {
                self.phase = .failed(error.localizedDescription)
                self.appendLog("Determinate Nix install failed: \(error.localizedDescription)")
            }
        }
    }

    func initializeManagedFlakeOnly() {
        guard !isBusy else { return }
        showLogs = true
        do {
            try envManager.initializeStoreFlake(
                config: config,
                useDeterminateNix: envStatus.isDeterminateNix || true
            ) { line in
                self.appendLog(line)
            }
            refreshLocalState()
            phase = .succeeded("Initialized Nix App Store flake at \(config.flakePath).")
        } catch {
            phase = .failed(error.localizedDescription)
            appendLog("Failed to initialize flake: \(error.localizedDescription)")
        }
    }

    func bootstrapNixDarwin() {
        guard !isBusy else { return }
        phase = .bootstrapping("nix-darwin")
        showLogs = true
        logs.removeAll()

        let currentConfig = config
        let manager = envManager
        activeTask = Task {
            do {
                try await Task.detached(priority: .userInitiated) {
                    try await manager.bootstrapNixDarwin(config: currentConfig) { line in
                        Task { @MainActor in
                            self.appendLog(line)
                        }
                    }
                }.value
                self.refreshLocalState()
                self.phase = .succeeded("nix-darwin is installed and active.")
            } catch {
                self.phase = .failed(error.localizedDescription)
                self.appendLog("nix-darwin bootstrap failed: \(error.localizedDescription)")
            }
        }
    }

    func toggleLaunchAgent(enabled: Bool) {
        let executablePath = Bundle.main.executablePath ?? ProcessInfo.processInfo.arguments.first ?? ""
        do {
            if enabled {
                try LaunchAgentManager.installUserAgent(
                    executablePath: executablePath,
                    config: config
                ) { line in
                    self.appendLog(line)
                }
            } else {
                try LaunchAgentManager.removeUserAgent { line in
                    self.appendLog(line)
                }
            }
            refreshLocalState()
        } catch {
            phase = .failed(error.localizedDescription)
            appendLog("LaunchAgent error: \(error.localizedDescription)")
        }
    }

    func sendTestNotification() {
        Task {
            await NotificationManager.shared.notifyOperationFinished(
                title: "Nix App Store Notifications Active",
                message: "You will be notified whenever your Nix apps have updates available."
            )
        }
    }

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f
    }()
}
