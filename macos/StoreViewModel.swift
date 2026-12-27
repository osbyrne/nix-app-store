import AppKit
import Foundation
import SwiftUI

@MainActor
final class StoreViewModel: ObservableObject {
    @Published var selectedTab: StoreSidebarTab = .discover
    @Published var config = AppConfig()
    @Published var defaultStorePath: String = "~/.config/nix-app-store"
    @Published var defaultHostName: String = "mac"
    @Published var appVersion: String = "0.10.0"
    @Published var envStatus = EnvironmentStatus()
    @Published var manifest = StoreManifest()
    @Published var externalSources: [ExternalPackageSource] = []
    @Published var checkResult: CheckResult?
    @Published var installedBundles: [String: String] = [:]
    @Published var duplicates: [DuplicateAppInfo] = []
    @Published var migratableStandaloneApps: [StandaloneAppCandidate] = []
    @Published var curatedApps: [CatalogApp] = []
    @Published var selfBundlePath: String = ""
    @Published var isNixManagedSelf: Bool = false
    @Published var dotfilesSnippet: String = ""

    @Published var storeUpdate = StoreSelfUpdateState()
    @Published var phase: StorePhase = .idle
    @Published var activeTargetID: String?
    @Published var latestLogLine: String = ""
    @Published var logs: [String] = []

    // Discover & search
    @Published var searchQuery: String = ""
    @Published var selectedCategory: String = "All"
    @Published var liveSearchResults: [CatalogApp] = []
    @Published var isSearchingNixpkgs: Bool = false
    @Published var searchError: String?

    // Modals & sheets
    @Published var pendingInstallRequest: InstallRequest?
    @Published var pendingRemovalEntry: StoreAppEntry?
    @Published var pendingMoveToApplications: MoveToApplicationsRequest?
    @Published var pendingKeepStandalone: DuplicateAppInfo?
    @Published var pendingMigrateToNix: StandaloneAppCandidate?
    @Published var pendingExternalSourceRemoval: ExternalPackageSource?
    @Published var showCustomFlakeSheet: Bool = false
    @Published var showExternalSourceSheet: Bool = false
    @Published var showMoveToNixConfirmation: Bool = false
    @Published var deepLinkError: String?

    let core = CoreClient()
    private var hasBootstrapped = false

    init() {
        core.setLogHandler { [weak self] line in
            Task { @MainActor in
                self?.appendLog(line)
            }
        }
        Task {
            await bootstrap()
        }
    }

    var isBusy: Bool { phase.isBusy }

    var updatesCount: Int {
        checkResult?.totalUpdateCount ?? 0
    }

    var formattedLogs: String {
        logs.joined(separator: "\n")
    }

    var filteredCuratedApps: [CatalogApp] {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return curatedApps.filter { app in
            let catOK = selectedCategory == "All" || (app.category ?? "All") == selectedCategory
            guard catOK else { return false }
            if q.isEmpty { return true }
            return app.name.lowercased().contains(q)
                || app.attr.lowercased().contains(q)
                || app.summary.lowercased().contains(q)
        }
    }

    func appendLog(_ line: String) {
        let cleaned = line.trimmingCharacters(in: .newlines)
        guard !cleaned.isEmpty else { return }
        latestLogLine = cleaned
        let ts = Self.timeFormatter.string(from: Date())
        logs.append("[\(ts)] \(cleaned)")
        if logs.count > 1500 {
            logs.removeFirst(logs.count - 1500)
        }
    }

    func clearLogs() {
        logs.removeAll()
        latestLogLine = ""
    }

    func dismissPhase() {
        if !phase.isBusy {
            phase = .idle
        }
    }

    private func configDict(_ cfg: AppConfig? = nil) -> [String: Any] {
        let c = cfg ?? config
        return [
            "flakePath": c.flakePath,
            "hostName": c.hostName,
            "nixBin": c.nixBin,
            "darwinRebuildBin": c.darwinRebuildBin,
            "allowUnfree": c.allowUnfree,
            "updateCheckIntervalSeconds": c.updateCheckIntervalSeconds
        ]
    }

    private func applyStatePayload(_ state: CoreStatePayload, initial: Bool) {
        config = state.config
        defaultStorePath = state.defaultStorePath
        defaultHostName = state.defaultHostName
        appVersion = state.appVersion
        envStatus = state.envStatus
        manifest = state.manifest
        externalSources = state.externalCatalog.sources
        installedBundles = state.installedBundles
        duplicates = state.duplicates ?? []
        migratableStandaloneApps = state.migratableStandaloneApps ?? []
        selfBundlePath = state.selfBundlePath
        isNixManagedSelf = state.isNixManagedSelf
        dotfilesSnippet = state.dotfilesSnippet
        if let curated = state.curatedApps {
            curatedApps = curated
        }
        if let cached = state.checkResult {
            checkResult = cached
        }
        updateDockBadge()
        if initial && (!envStatus.nixInstalled || !envStatus.darwinRebuildInstalled) {
            selectedTab = .setup
        }
    }

    private func updateDockBadge() {
        let count = updatesCount
        NSApp.dockTile.badgeLabel = count > 0 ? "\(count)" : nil
    }

    // MARK: - Core State & Settings

    func bootstrap() async {
        guard !hasBootstrapped else { return }
        hasBootstrapped = true
        do {
            let (state, _) = try await core.callDecoded(CoreStatePayload.self, op: "get_state")
            applyStatePayload(state, initial: true)
        } catch {
            phase = .failed(error.localizedDescription)
            appendLog("Bootstrap error: \(error.localizedDescription)")
        }
    }

    func refreshLocalState() {
        Task {
            await refreshLocalStateAsync()
        }
    }

    func refreshLocalStateAsync() async {
        do {
            let (state, _) = try await core.callDecoded(
                CoreStatePayload.self,
                op: "refresh_local",
                params: ["config": configDict()]
            )
            applyStatePayload(state, initial: false)
        } catch {
            appendLog("Refresh failed: \(error.localizedDescription)")
        }
    }

    func saveConfig(_ updated: AppConfig) {
        storeUpdate = StoreSelfUpdateState(current: appVersion)
        Task {
            do {
                let (state, msg) = try await core.callDecoded(
                    CoreStatePayload.self,
                    op: "save_config",
                    params: ["config": configDict(updated)]
                )
                applyStatePayload(state, initial: false)
                phase = .succeeded(msg)
                appendLog("Saved configuration (flake: \(config.flakePath), host: \(config.hostName)).")
            } catch {
                phase = .failed(error.localizedDescription)
                appendLog("Save settings failed: \(error.localizedDescription)")
            }
        }
    }

    // MARK: - App Lookup & Launching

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

    func bundlePath(forAttr attr: String, name: String? = nil, flakeUrl: String? = nil) -> String? {
        let leaf = attr.components(separatedBy: ".").last ?? attr
        let stripped = leaf
            .replacingOccurrences(of: "-bin", with: "")
            .replacingOccurrences(of: "-desktop", with: "")
            .replacingOccurrences(of: "-macos", with: "")

        var repoLeaf = ""
        if let flakeUrl, !flakeUrl.isEmpty {
            let withoutFragment = flakeUrl.components(separatedBy: "#").first ?? flakeUrl
            let withoutQuery = withoutFragment.components(separatedBy: "?").first ?? withoutFragment
            let slashParts = withoutQuery.split(separator: "/")
            if slashParts.count >= 2, let last = slashParts.last {
                repoLeaf = String(last)
            }
        }

        let candidates = [
            attr,
            attr.lowercased(),
            leaf,
            leaf.lowercased(),
            stripped,
            stripped.lowercased(),
            name ?? "",
            name?.lowercased() ?? "",
            repoLeaf,
            repoLeaf.lowercased()
        ].filter { !$0.isEmpty }

        for key in candidates {
            if let path = installedBundles[key] {
                return path
            }
        }

        let lowerCandidates = Array(Set(candidates.map { $0.lowercased() })).sorted()
        let sortedKeys = installedBundles.keys.sorted { lhs, rhs in
            if lhs.count != rhs.count { return lhs.count < rhs.count }
            return lhs < rhs
        }
        for cand in lowerCandidates where cand.count >= 3 {
            for key in sortedKeys {
                let lowerKey = key.lowercased()
                if lowerKey.hasPrefix("\(cand)-")
                    || lowerKey.hasPrefix("\(cand) ")
                    || cand.hasPrefix("\(lowerKey)-")
                    || cand.hasPrefix("\(lowerKey) ")
                {
                    return installedBundles[key]
                }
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

    // MARK: - Deep Links & Custom Install Input

    func handleIncomingURL(_ url: URL) {
        appendLog("Received deep link: \(url.absoluteString)")
        Task {
            do {
                let (parsed, _) = try await core.callDecoded(
                    ParsedDeepLinkPayload.self,
                    op: "parse_link",
                    params: ["input": url.absoluteString]
                )
                applyParsedLink(parsed)
            } catch {
                deepLinkError = error.localizedDescription
                appendLog("Rejected deep link: \(error.localizedDescription)")
            }
        }
    }

    func parseCustomInstallInput(_ input: String, customName: String) async throws -> ParsedDeepLinkPayload {
        let (parsed, _) = try await core.callDecoded(
            ParsedDeepLinkPayload.self,
            op: "parse_link",
            params: ["input": input, "customName": customName]
        )
        return parsed
    }

    func applyParsedLink(_ parsed: ParsedDeepLinkPayload) {
        switch parsed.kind {
        case "install":
            pendingInstallRequest = parsed.request
        case "updates":
            selectedTab = .updates
        case "installed":
            selectedTab = .installed
        case "setup":
            selectedTab = .setup
        case "search":
            selectedTab = .discover
            searchQuery = parsed.query ?? ""
            if !searchQuery.isEmpty {
                searchNixpkgsNow()
            }
        default:
            break
        }
    }

    func buildInstallLink(kind: StoreAppKind, target: String, name: String) async -> BuiltInstallLink? {
        do {
            let (built, _) = try await core.callDecoded(
                BuiltInstallLink.self,
                op: "build_link",
                params: ["kind": kind.rawValue, "target": target, "name": name]
            )
            return built
        } catch {
            return nil
        }
    }

    // MARK: - Discover Search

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
        isSearchingNixpkgs = true
        searchError = nil

        Task {
            do {
                let (results, _) = try await core.callDecoded(
                    [CatalogApp].self,
                    op: "search_nixpkgs",
                    params: ["config": configDict(), "query": query]
                )
                isSearchingNixpkgs = false
                liveSearchResults = results
                if results.isEmpty {
                    searchError = "No nixpkgs packages matched \"\(query)\"."
                }
            } catch {
                isSearchingNixpkgs = false
                searchError = error.localizedDescription
            }
        }
    }

    // MARK: - Install / Remove / Update Operations

    func promptInstall(catalogApp: CatalogApp) {
        pendingInstallRequest = InstallRequest(
            displayName: catalogApp.name,
            kind: .nixpkgs,
            targetSummary: "nixpkgs#\(catalogApp.attr)",
            isThirdParty: false,
            nixpkgsAttr: catalogApp.attr,
            description: catalogApp.summary
        )
    }

    func confirmInstall(_ request: InstallRequest) {
        guard !isBusy else { return }
        pendingInstallRequest = nil
        phase = .installing(request.displayName)
        appendLog("Installing \(request.displayName) (\(request.resolvedTargetSummary))...")

        var params: [String: Any] = [
            "config": configDict(),
            "displayName": request.displayName,
            "kind": request.kind.rawValue
        ]
        if let v = request.nixpkgsAttr { params["nixpkgsAttr"] = v }
        if let v = request.flakeUrl { params["flakeUrl"] = v }
        if let v = request.outputAttr { params["outputAttr"] = v }
        if let v = request.githubRepo { params["githubRepo"] = v }
        if let v = request.assetName { params["assetName"] = v }
        if let v = request.assetSha256 { params["assetSha256"] = v }
        if let v = request.description { params["description"] = v }
        if let v = request.sourceUrl { params["sourceUrl"] = v }

        Task {
            do {
                let (state, msg) = try await core.callDecoded(CoreStatePayload.self, op: "install_app", params: params)
                applyStatePayload(state, initial: false)
                phase = .succeeded(msg)
                await NotificationManager.shared.notifyOperationFinished(
                    title: "Installed \(request.displayName)",
                    message: "\(request.displayName) is now ready in your Applications."
                )
            } catch {
                phase = .failed(error.localizedDescription)
                appendLog("Install failed: \(error.localizedDescription)")
                refreshLocalState()
            }
        }
    }

    func confirmRemove(_ entry: StoreAppEntry) {
        guard !isBusy else { return }
        pendingRemovalEntry = nil
        phase = .removing(entry.name)
        appendLog("Removing \(entry.name)...")

        Task {
            do {
                let (state, msg) = try await core.callDecoded(
                    CoreStatePayload.self,
                    op: "remove_app",
                    params: ["config": configDict(), "id": entry.id]
                )
                applyStatePayload(state, initial: false)
                phase = .succeeded(msg)
                await NotificationManager.shared.notifyOperationFinished(
                    title: "Removed \(entry.name)",
                    message: "\(entry.name) was removed from your Nix configuration."
                )
            } catch {
                phase = .failed(error.localizedDescription)
                appendLog("Remove failed: \(error.localizedDescription)")
                refreshLocalState()
            }
        }
    }

    func trashDuplicate(_ dup: DuplicateAppInfo) {
        guard !isBusy else { return }
        phase = .removing("duplicate \(dup.appName)")
        activeTargetID = dup.manifestEntryID
        appendLog("Moving duplicate \(dup.standalonePath) to Trash...")

        Task {
            defer { activeTargetID = nil }
            do {
                let (state, msg) = try await core.callDecoded(
                    CoreStatePayload.self,
                    op: "trash_duplicate",
                    params: ["config": configDict(), "path": dup.standalonePath]
                )
                applyStatePayload(state, initial: false)
                phase = .succeeded(msg)
            } catch {
                phase = .failed(error.localizedDescription)
                appendLog("Trash duplicate failed: \(error.localizedDescription)")
                await refreshLocalStateAsync()
            }
        }
    }

    func trashAllDuplicates() {
        guard !isBusy, !duplicates.isEmpty else { return }
        phase = .removing("duplicate apps")
        appendLog("Moving \(duplicates.count) duplicate standalone app(s) to Trash...")

        Task {
            do {
                let (state, msg) = try await core.callDecoded(
                    CoreStatePayload.self,
                    op: "trash_all_duplicates",
                    params: ["config": configDict()]
                )
                applyStatePayload(state, initial: false)
                phase = .succeeded(msg)
            } catch {
                phase = .failed(error.localizedDescription)
                appendLog("Trash duplicates failed: \(error.localizedDescription)")
                await refreshLocalStateAsync()
            }
        }
    }

    func confirmMoveToApplications(_ request: MoveToApplicationsRequest) {
        guard !isBusy else { return }
        pendingMoveToApplications = nil
        phase = .updating(request.entry.name)
        activeTargetID = request.entry.id
        appendLog("Moving \(request.entry.name) to /Applications and removing from Nix App Store...")

        Task {
            defer { activeTargetID = nil }
            do {
                let (state, msg) = try await core.callDecoded(
                    CoreStatePayload.self,
                    op: "move_app_to_applications",
                    params: [
                        "config": configDict(),
                        "id": request.entry.id,
                        "bundlePath": request.bundlePath
                    ]
                )
                applyStatePayload(state, initial: false)
                phase = .succeeded(msg)
            } catch {
                phase = .failed(error.localizedDescription)
                appendLog("Move to /Applications failed: \(error.localizedDescription)")
                await refreshLocalStateAsync()
            }
        }
    }

    func confirmKeepStandalone(_ dup: DuplicateAppInfo) {
        guard !isBusy else { return }
        pendingKeepStandalone = nil
        phase = .removing(dup.appName)
        activeTargetID = dup.manifestEntryID
        appendLog("Keeping \(dup.standalonePath) and removing \(dup.appName) from Nix App Store...")

        Task {
            defer { activeTargetID = nil }
            do {
                let (state, msg) = try await core.callDecoded(
                    CoreStatePayload.self,
                    op: "keep_standalone_app",
                    params: [
                        "config": configDict(),
                        "id": dup.manifestEntryID
                    ]
                )
                applyStatePayload(state, initial: false)
                phase = .succeeded(msg)
            } catch {
                phase = .failed(error.localizedDescription)
                appendLog("Keep standalone failed: \(error.localizedDescription)")
                await refreshLocalStateAsync()
            }
        }
    }

    func confirmMigrateStandaloneToNix(_ candidate: StandaloneAppCandidate) {
        guard !isBusy else { return }
        pendingMigrateToNix = nil
        phase = .installing(candidate.catalogName)
        activeTargetID = candidate.id
        appendLog("Moving \(candidate.appName) (\(candidate.bundlePath)) into Nix App Store...")

        Task {
            defer { activeTargetID = nil }
            do {
                let (state, msg) = try await core.callDecoded(
                    CoreStatePayload.self,
                    op: "migrate_standalone_to_nix",
                    params: [
                        "config": configDict(),
                        "nixpkgsAttr": candidate.catalogAttr,
                        "displayName": candidate.catalogName,
                        "standalonePath": candidate.bundlePath,
                        "description": candidate.summary
                    ]
                )
                applyStatePayload(state, initial: false)
                phase = .succeeded(msg)
                await NotificationManager.shared.notifyOperationFinished(
                    title: "Moved \(candidate.catalogName) to Nix App Store",
                    message: "\(candidate.catalogName) is now managed by Nix and the old standalone copy was moved to Trash."
                )
            } catch {
                phase = .failed(error.localizedDescription)
                appendLog("Migration to Nix failed: \(error.localizedDescription)")
                await refreshLocalStateAsync()
            }
        }
    }

    func checkStoreUpdate() {
        guard !storeUpdate.checking, !isBusy else { return }
        storeUpdate.checking = true
        storeUpdate.action = nil
        storeUpdate.message = "Checking for app updates…"

        Task {
            defer { storeUpdate.checking = false }
            do {
                let (reply, _) = try await core.callDecoded(
                    StoreUpdateReply.self,
                    op: "check_store_update",
                    params: ["config": configDict()]
                )
                storeUpdate.checked = true
                if let err = reply.error, !err.isEmpty {
                    storeUpdate.message = err
                    return
                }
                let cur = reply.current ?? appVersion
                storeUpdate.current = cur
                storeUpdate.channel = reply.channel ?? "github"

                if reply.channel == "github" {
                    if let avail = reply.available, !avail.isEmpty {
                        storeUpdate.action = .restart(version: avail)
                        storeUpdate.message = "\(cur) → \(avail) from GitHub"
                    } else {
                        storeUpdate.action = nil
                        storeUpdate.message = "\(cur) · Up to date"
                    }
                } else if reply.channel == "nix" {
                    if reply.managed == true, let inp = reply.input, !inp.isEmpty {
                        storeUpdate.action = .updateInput(input: inp)
                        storeUpdate.message = "\(cur) · Managed by Nix (\(inp))"
                    } else {
                        storeUpdate.action = nil
                        storeUpdate.message = "\(cur) · Update through the owning Nix profile or flake."
                    }
                }
            } catch {
                storeUpdate.checked = true
                storeUpdate.message = error.localizedDescription
            }
        }
    }

    func applyStoreUpdate() {
        guard !isBusy, let action = storeUpdate.action else { return }
        switch action {
        case .updateInput(let input):
            updateSingleInput(input, displayName: "Nix App Store", isStore: true)
        case .restart(let version):
            phase = .updating("Nix App Store")
            storeUpdate.message = "Downloading and verifying \(version)…"
            Task {
                do {
                    _ = try await core.call(
                        op: "apply_store_update",
                        params: [
                            "config": configDict(),
                            "version": version,
                            "parentPid": Int(ProcessInfo.processInfo.processIdentifier),
                        ]
                    )
                    core.shutdown()
                    NSApp.terminate(nil)
                } catch {
                    storeUpdate.message = error.localizedDescription
                    phase = .failed(error.localizedDescription)
                }
            }
        }
    }

    func checkForUpdates() {
        guard !isBusy else { return }
        checkStoreUpdate()
        phase = .checking
        activeTargetID = nil
        latestLogLine = "Checking for updates in \(config.flakePath)..."
        appendLog("Checking for updates in \(config.flakePath)...")

        Task {
            do {
                let (result, _) = try await core.callDecoded(
                    CheckResult.self,
                    op: "check_updates",
                    params: ["config": configDict()]
                )
                checkResult = result
                updateDockBadge()
                await refreshLocalStateAsync()
                phase = .idle
                if result.hasAnyUpdate {
                    appendLog("Found \(result.totalUpdateCount) package update(s).")
                } else {
                    appendLog("Everything is up to date.")
                }
            } catch {
                phase = .failed(error.localizedDescription)
                appendLog("Check failed: \(error.localizedDescription)")
            }
        }
    }

    func updateAll() {
        guard !isBusy else { return }
        phase = .updating("all apps")
        activeTargetID = "all"
        appendLog("Starting Update All...")

        let extIDs = checkResult?.externalSources.filter(\.hasAnyUpdate).map(\.sourceID) ?? []
        Task {
            defer { activeTargetID = nil }
            do {
                let (refreshed, msg) = try await core.callDecoded(
                    CheckResult.self,
                    op: "update_all",
                    params: ["config": configDict(), "externalSourceIds": extIDs]
                )
                checkResult = refreshed
                updateDockBadge()
                await refreshLocalStateAsync()
                phase = .succeeded(msg)
                await NotificationManager.shared.notifyOperationFinished(
                    title: "Nix App Store update complete",
                    message: "Your Nix apps and system configuration are up to date."
                )
            } catch {
                phase = .failed(error.localizedDescription)
                appendLog("Update failed: \(error.localizedDescription)")
                await NotificationManager.shared.notifyOperationFinished(
                    title: "Nix App Store update failed",
                    message: error.localizedDescription
                )
            }
        }
    }

    func updateSingleInput(_ inputName: String, displayName: String, targetID: String? = nil, isStore: Bool = false) {
        guard !isBusy else { return }
        phase = .updating(displayName)
        activeTargetID = targetID ?? inputName
        appendLog("Updating \(displayName) (input: \(inputName))...")

        Task {
            defer { activeTargetID = nil }
            do {
                let (refreshed, msg) = try await core.callDecoded(
                    CheckResult.self,
                    op: "update_input",
                    params: ["config": configDict(), "inputName": inputName, "displayName": displayName]
                )
                checkResult = refreshed
                updateDockBadge()
                await refreshLocalStateAsync()
                if isStore {
                    storeUpdate.action = nil
                    storeUpdate.message = "Nix configuration applied. Reopen the store from Nix Apps."
                }
                phase = .succeeded(msg)
            } catch {
                phase = .failed(error.localizedDescription)
                appendLog("Update failed: \(error.localizedDescription)")
            }
        }
    }

    func updateGithubApp(entryID: String, displayName: String) {
        guard !isBusy else { return }
        phase = .updating(displayName)
        activeTargetID = entryID
        appendLog("Updating GitHub release app \(displayName)...")

        Task {
            defer { activeTargetID = nil }
            do {
                let (refreshed, msg) = try await core.callDecoded(
                    CheckResult.self,
                    op: "update_github_app",
                    params: ["config": configDict(), "id": entryID]
                )
                checkResult = refreshed
                updateDockBadge()
                await refreshLocalStateAsync()
                phase = .succeeded(msg)
            } catch {
                phase = .failed(error.localizedDescription)
                appendLog("GitHub update failed: \(error.localizedDescription)")
            }
        }
    }

    // MARK: - External Sources

    func addExternalSource(
        name: String,
        kind: ExternalSourceKind,
        sourcePath: String,
        outputAttr: String,
        packageAttr: String,
        profilePath: String,
        updateCommand: String
    ) async throws {
        let src: [String: Any] = [
            "name": name,
            "kind": kind.rawValue,
            "sourcePath": sourcePath,
            "outputAttr": outputAttr,
            "packageAttr": packageAttr,
            "profilePath": profilePath,
            "updateCommand": updateCommand
        ]
        let (state, msg) = try await core.callDecoded(
            CoreStatePayload.self,
            op: "add_external",
            params: ["config": configDict(), "source": src]
        )
        applyStatePayload(state, initial: false)
        appendLog(msg)
    }

    func removeExternalSource(_ source: ExternalPackageSource) {
        Task {
            do {
                let (state, msg) = try await core.callDecoded(
                    CoreStatePayload.self,
                    op: "remove_external",
                    params: ["config": configDict(), "id": source.id]
                )
                applyStatePayload(state, initial: false)
                appendLog(msg)
            } catch {
                phase = .failed(error.localizedDescription)
            }
        }
    }

    func updateExternalSource(_ source: ExternalPackageSource) {
        guard !isBusy else { return }
        phase = .updating(source.name)
        activeTargetID = source.id
        appendLog("Updating external source \(source.name)...")

        Task {
            defer { activeTargetID = nil }
            do {
                let (refreshed, msg) = try await core.callDecoded(
                    CheckResult.self,
                    op: "update_external",
                    params: ["config": configDict(), "sourceId": source.id]
                )
                checkResult = refreshed
                updateDockBadge()
                await refreshLocalStateAsync()
                phase = .succeeded(msg)
                await NotificationManager.shared.notifyOperationFinished(
                    title: "Updated \(source.name)",
                    message: "The external Nix installation is now up to date."
                )
            } catch {
                phase = .failed(error.localizedDescription)
                appendLog("External update failed: \(error.localizedDescription)")
            }
        }
    }

    // MARK: - Setup & Bootstrap

    func installDeterminateNix() {
        guard !isBusy else { return }
        phase = .bootstrapping("Determinate Nix")
        Task {
            do {
                let (state, msg) = try await core.callDecoded(
                    CoreStatePayload.self,
                    op: "install_determinate_nix",
                    params: ["config": configDict()]
                )
                applyStatePayload(state, initial: false)
                phase = .succeeded(msg)
            } catch {
                phase = .failed(error.localizedDescription)
                appendLog("Determinate Nix install failed: \(error.localizedDescription)")
            }
        }
    }

    func initializeManagedFlakeOnly() {
        guard !isBusy else { return }
        Task {
            do {
                let (state, msg) = try await core.callDecoded(
                    CoreStatePayload.self,
                    op: "init_flake",
                    params: ["config": configDict()]
                )
                applyStatePayload(state, initial: false)
                phase = .succeeded(msg)
            } catch {
                phase = .failed(error.localizedDescription)
                appendLog("Failed to initialize flake: \(error.localizedDescription)")
            }
        }
    }

    func bootstrapNixDarwin() {
        guard !isBusy else { return }
        phase = .bootstrapping("nix-darwin")
        Task {
            do {
                let (state, msg) = try await core.callDecoded(
                    CoreStatePayload.self,
                    op: "bootstrap_nix_darwin",
                    params: ["config": configDict()]
                )
                applyStatePayload(state, initial: false)
                phase = .succeeded(msg)
            } catch {
                phase = .failed(error.localizedDescription)
                appendLog("nix-darwin bootstrap failed: \(error.localizedDescription)")
            }
        }
    }

    func toggleLaunchAgent(enabled: Bool) {
        let exePath = Bundle.main.executablePath ?? ProcessInfo.processInfo.arguments.first ?? ""
        Task {
            do {
                let (state, msg) = try await core.callDecoded(
                    CoreStatePayload.self,
                    op: "toggle_launch_agent",
                    params: ["config": configDict(), "enabled": enabled, "executablePath": exePath]
                )
                applyStatePayload(state, initial: false)
                appendLog(msg)
            } catch {
                phase = .failed(error.localizedDescription)
                appendLog("LaunchAgent error: \(error.localizedDescription)")
            }
        }
    }

    func moveSelfToNix() {
        guard !isBusy, !isNixManagedSelf, !selfBundlePath.isEmpty else { return }
        phase = .updating("Nix App Store")
        appendLog("Moving Nix App Store (\(selfBundlePath)) into Nix...")

        let pid = Int(ProcessInfo.processInfo.processIdentifier)
        Task {
            do {
                _ = try await core.call(
                    op: "move_self_to_nix",
                    params: [
                        "config": configDict(),
                        "oldBundlePath": selfBundlePath,
                        "parentPid": pid
                    ]
                )
                core.shutdown()
                NSApp.terminate(nil)
            } catch {
                phase = .failed(error.localizedDescription)
                appendLog("Move to Nix failed: \(error.localizedDescription)")
                refreshLocalState()
            }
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
