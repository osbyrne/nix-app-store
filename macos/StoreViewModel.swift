import AppKit
import Foundation
import SwiftUI

@MainActor
final class StoreViewModel: ObservableObject {
    @Published var isShowingSettings: Bool = false
    @Published var config = AppConfig()
    @Published var appVersion: String = Bundle.main.appShortVersion
    @Published var envStatus = EnvironmentStatus()
    @Published var manifest = StoreManifest()
    @Published var externalSources: [ExternalPackageSource] = []
    @Published var checkResult: CheckResult?
    @Published var installedBundles: [String: String] = [:]
    @Published var duplicates: [DuplicateAppInfo] = []
    @Published var migratableStandaloneApps: [StandaloneAppCandidate] = []
    @Published var homebrew = HomebrewStatus()
    @Published var isScanningHomebrew: Bool = false
    @Published var curatedApps: [CatalogApp] = []
    @Published var selfBundlePath: String = ""
    @Published var isNixManagedSelf: Bool = false
    @Published var dotfilesSnippet: String = ""

    @Published var storeUpdate = StoreSelfUpdateState()
    @Published var phase: StorePhase = .idle
    @Published var activeOperations: [QueuedOperation] = []
    @Published var queuedOperations: [QueuedOperation] = []
    @Published var latestLogLine: String = ""
    @Published var logs: [String] = []

    // Unified smart input (search + URL/flake/GitHub/DMG)
    @Published var unifiedInput: String = ""
    @Published var liveSearchResults: [CatalogApp] = []
    @Published var isSearchingNixpkgs: Bool = false
    @Published var searchError: String?
    @Published var inputActionError: String?
    @Published var isParsingInput: Bool = false

    // DMG takeover & default handler
    @Published var isDefaultDmgHandler: Bool = false
    @Published var currentDmgHandlerName: String = "DiskImageMounter"
    @Published var showFirstLaunchDmgPrompt: Bool = false
    @Published var pendingDmgInspection: DmgInspectionResult?
    @Published var isInspectingDmg: Bool = false
    @Published var dmgError: String?

    // Modals & sheets
    @Published var pendingInstallRequest: InstallRequest?
    @Published var pendingRemovalEntry: StoreAppEntry?
    @Published var pendingMoveToApplications: MoveToApplicationsRequest?
    @Published var pendingKeepStandalone: DuplicateAppInfo?
    @Published var pendingExternalSourceRemoval: ExternalPackageSource?
    @Published var showExternalSourceSheet: Bool = false
    @Published var showMoveToNixConfirmation: Bool = false
    @Published var showAdoptHomebrewConfirmation: Bool = false
    @Published var showUninstallHomebrewConfirmation: Bool = false
    @Published var deepLinkError: String?
    @Published var pendingScrollToLogs: Bool = false
    @Published var scrollToLogsTrigger: Int = 0
    @Published var scrollToChecklistTrigger: Int = 0
    @Published var pendingScrollToChecklist: Bool = false
    @Published var hasLoadedInitialState: Bool = false

    let core = CoreClient()
    let queryCore = CoreClient()
    private var hasBootstrapped = false
    private var isQueueRunnerActive = false
    private var autoDismissTask: Task<Void, Never>?
    private var debouncedSearchTask: Task<Void, Never>?
    private var searchGeneration: Int = 0
    private static let promptedDmgDefaultsKey = "hasPromptedForDefaultDmgHandler"

    init() {
        #if WEBSITE_CAPTURE
        configureWebsitePreview()
        #else
        core.setLogHandler { [weak self] line in
            Task { @MainActor in
                self?.appendLog(line)
            }
        }
        queryCore.setLogHandler { [weak self] line in
            Task { @MainActor in
                self?.appendLog(line)
            }
        }
        Task {
            await bootstrap()
        }
        #endif
    }

    func shutdownWorkers() {
        core.shutdown()
        queryCore.shutdown()
    }

    func openSettings() {
        pendingScrollToChecklist = false
        isShowingSettings = true
    }

    func openSetupChecklist() {
        pendingScrollToChecklist = true
        isShowingSettings = true
        scrollToChecklistTrigger += 1
    }

    func closeSettings() {
        pendingScrollToChecklist = false
        isShowingSettings = false
    }

    func toggleSettings() {
        pendingScrollToChecklist = false
        isShowingSettings.toggle()
    }

    func openLogs() {
        pendingScrollToChecklist = false
        pendingScrollToLogs = true
        isShowingSettings = true
        scrollToLogsTrigger += 1
    }

    var setupChecklistIncompleteCount: Int {
        var count = 0
        if !envStatus.nixInstalled { count += 1 }
        if !envStatus.darwinRebuildInstalled { count += 1 }
        if !envStatus.flakeExists { count += 1 }
        if !isDefaultDmgHandler { count += 1 }
        if homebrew.installed && !homebrew.managedByNix { count += 1 }
        if !envStatus.launchAgentInstalled { count += 1 }
        if !isNixManagedSelf { count += 1 }
        return count
    }

    var isSetupChecklistComplete: Bool {
        setupChecklistIncompleteCount == 0
    }

    var showSetupWarningButton: Bool {
        hasLoadedInitialState && !isSetupChecklistComplete
    }

    var setupChecklistTooltip: String {
        let remaining = setupChecklistIncompleteCount
        return remaining == 1
            ? "Setup Checklist (1 item remaining)"
            : "Setup Checklist (\(remaining) items remaining)"
    }

    var lastCheckedTooltip: String {
        if let checkedAt = checkResult?.checkedAt, !checkedAt.isEmpty {
            return "Last checked \(RelativeTimeFormatter.format(iso8601: checkedAt))"
        }
        return "Check for Nix and GitHub Release updates"
    }

    var isBusy: Bool { phase.isBusy || !activeOperations.isEmpty }

    var selfNixUpdateItem: AppUpdateItem? {
        checkResult?.items.first {
            $0.pname.lowercased() == "nix-app-store" && $0.hasUpdate
        }
    }

    var hasSelfStoreUpdate: Bool {
        storeUpdate.hasPendingGithubUpdate || selfNixUpdateItem != nil
    }

    var updatesCount: Int {
        let pkgUpdates = checkResult?.totalUpdateCount ?? 0
        // Nix self-updates are already counted inside `checkResult.totalUpdateCount`;
        // only GitHub self-updates live outside `checkResult`.
        let githubSelfUpdateCount = storeUpdate.hasPendingGithubUpdate ? 1 : 0
        return pkgUpdates + githubSelfUpdateCount
    }

    var hasAnyUpdate: Bool {
        (checkResult?.hasAnyUpdate ?? false) || storeUpdate.hasPendingGithubUpdate
    }

    var formattedLogs: String {
        logs.joined(separator: "\n")
    }

    var detectedInputIntent: DetectedInputIntent {
        Self.classifyInput(unifiedInput)
    }

    var searchFilterText: String {
        if case .search(let q) = detectedInputIntent {
            return q
        }
        return ""
    }

    var activeTargetKeys: Set<String> {
        Set(activeOperations.map(\.targetKey))
    }

    var queuedTargetKeys: Set<String> {
        Set(queuedOperations.map(\.targetKey))
    }

    func isActive(targetKey: String) -> Bool {
        activeTargetKeys.contains(targetKey)
    }

    func isQueued(targetKey: String) -> Bool {
        queuedTargetKeys.contains(targetKey)
    }

    func cancelQueuedOperation(id: UUID) {
        queuedOperations.removeAll { $0.id == id }
    }

    func cancelQueuedOperation(targetKey: String) {
        queuedOperations.removeAll { $0.targetKey == targetKey }
    }

    func clearQueuedOperations() {
        queuedOperations.removeAll()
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
        autoDismissTask?.cancel()
        if !phase.isBusy {
            phase = .idle
        }
    }

    private func setSuccessPhase(_ message: String) {
        phase = .succeeded(message)
        scheduleAutoDismissIfIdle()
    }

    private func setFailedPhase(_ message: String) {
        autoDismissTask?.cancel()
        phase = .failed(message)
    }

    private func scheduleAutoDismissIfIdle() {
        autoDismissTask?.cancel()
        guard queuedOperations.isEmpty, activeOperations.isEmpty else { return }
        autoDismissTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            guard !Task.isCancelled, let self else { return }
            if case .succeeded = self.phase, self.queuedOperations.isEmpty, self.activeOperations.isEmpty {
                withAnimation(.spring(response: 0.32, dampingFraction: 0.85)) {
                    self.phase = .idle
                }
            }
        }
    }

    private func configDict(_ cfg: AppConfig? = nil) -> [String: Any] {
        let c = cfg ?? config
        return [
            "flakePath": c.flakePath,
            "nixBin": c.nixBin,
            "darwinRebuildBin": c.darwinRebuildBin,
            "updateCheckIntervalSeconds": c.updateCheckIntervalSeconds
        ]
    }

    private func applyStatePayload(_ state: CoreStatePayload, initial: Bool) {
        config = state.config
        appVersion = state.appVersion
        envStatus = state.envStatus
        manifest = state.manifest
        externalSources = state.externalCatalog.sources
        installedBundles = state.installedBundles
        duplicates = state.duplicates ?? []
        migratableStandaloneApps = state.migratableStandaloneApps ?? []
        if let hb = state.homebrew {
            homebrew = hb
        }
        selfBundlePath = state.selfBundlePath
        isNixManagedSelf = state.isNixManagedSelf
        dotfilesSnippet = state.dotfilesSnippet
        if let curated = state.curatedApps {
            curatedApps = curated
        }
        if let cached = state.checkResult {
            checkResult = cached
        }
        hasLoadedInitialState = true
        updateDockBadge()
        if initial && (!envStatus.nixInstalled || !envStatus.darwinRebuildInstalled) {
            openSetupChecklist()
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
        refreshDmgHandlerStatus()
        do {
            let (state, _) = try await core.callDecoded(CoreStatePayload.self, op: "get_state")
            applyStatePayload(state, initial: true)
            checkStoreUpdate()
            if homebrew.installed && !homebrew.packages.isEmpty {
                scanHomebrewWithNixpkgs()
            }
            maybeShowFirstLaunchDmgPrompt()
        } catch {
            setFailedPhase(error.localizedDescription)
            appendLog("Bootstrap error: \(error.localizedDescription)")
        }
    }

    func refreshLocalState() {
        refreshDmgHandlerStatus()
        Task {
            await refreshLocalStateAsync()
        }
    }

    func refreshLocalStateAsync() async {
        refreshDmgHandlerStatus()
        do {
            let (state, _) = try await core.callDecoded(
                CoreStatePayload.self,
                op: "refresh_local",
                params: ["config": configDict()]
            )
            applyStatePayload(state, initial: false)
            if homebrew.installed && !homebrew.packages.isEmpty {
                scanHomebrewWithNixpkgs()
            }
        } catch {
            appendLog("Refresh failed: \(error.localizedDescription)")
        }
    }

    func scanHomebrewWithNixpkgs() {
        guard !isScanningHomebrew else { return }
        isScanningHomebrew = true
        Task {
            defer { isScanningHomebrew = false }
            do {
                let (hb, _) = try await queryCore.callDecoded(
                    HomebrewStatus.self,
                    op: "scan_homebrew",
                    params: ["config": configDict()]
                )
                homebrew = hb
            } catch {
                appendLog("Homebrew nixpkgs scan failed: \(error.localizedDescription)")
            }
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
                setSuccessPhase(msg)
                appendLog("Saved configuration (flake: \(config.flakePath), host: \(config.hostName)).")
            } catch {
                setFailedPhase(error.localizedDescription)
                appendLog("Save settings failed: \(error.localizedDescription)")
            }
        }
    }

    // MARK: - DMG Default Handler & Inspection

    func refreshDmgHandlerStatus() {
        isDefaultDmgHandler = DmgDefaultHandler.isDefaultForDmg
        currentDmgHandlerName = DmgDefaultHandler.currentHandlerName
    }

    private func maybeShowFirstLaunchDmgPrompt() {
        guard DmgDefaultHandler.isBundledApp else { return }
        guard !isDefaultDmgHandler else {
            UserDefaults.standard.set(true, forKey: Self.promptedDmgDefaultsKey)
            return
        }
        if !UserDefaults.standard.bool(forKey: Self.promptedDmgDefaultsKey) {
            showFirstLaunchDmgPrompt = true
        }
    }

    func acceptFirstLaunchDmgPrompt() {
        UserDefaults.standard.set(true, forKey: Self.promptedDmgDefaultsKey)
        showFirstLaunchDmgPrompt = false
        setAsDefaultDmgHandler()
    }

    func dismissFirstLaunchDmgPrompt() {
        UserDefaults.standard.set(true, forKey: Self.promptedDmgDefaultsKey)
        showFirstLaunchDmgPrompt = false
    }

    func setAsDefaultDmgHandler() {
        Task {
            do {
                try await DmgDefaultHandler.setSelfAsDefault()
                refreshDmgHandlerStatus()
                setSuccessPhase("Nix App Store is now the default handler for .dmg files.")
                appendLog("Registered Nix App Store as default .dmg handler.")
            } catch {
                refreshDmgHandlerStatus()
                setFailedPhase("Could not set default .dmg handler: \(error.localizedDescription)")
                appendLog("Failed to set default .dmg handler: \(error.localizedDescription)")
            }
        }
    }

    func restoreDiskImageMounter() {
        Task {
            do {
                try await DmgDefaultHandler.restoreDiskImageMounter()
                refreshDmgHandlerStatus()
                setSuccessPhase("Restored DiskImageMounter as default for .dmg files.")
                appendLog("Restored DiskImageMounter as default .dmg handler.")
            } catch {
                refreshDmgHandlerStatus()
                setFailedPhase("Could not restore DiskImageMounter: \(error.localizedDescription)")
                appendLog("Failed to restore DiskImageMounter: \(error.localizedDescription)")
            }
        }
    }

    func handleIncomingDmgFile(_ url: URL) {
        let standardized = url.standardizedFileURL
        guard standardized.pathExtension.lowercased() == "dmg" else { return }
        isShowingSettings = false
        isInspectingDmg = true
        dmgError = nil
        appendLog("Inspecting disk image \(standardized.lastPathComponent)...")

        Task {
            defer { isInspectingDmg = false }
            do {
                let result = try await DmgInspector.inspect(dmgURL: standardized, curatedApps: curatedApps)
                pendingDmgInspection = result
                appendLog("Inspected \(result.fileName): app=\(result.appName), hasApp=\(result.hasAppBundle), github=\(result.githubRepo ?? "none"), nixpkgs=\(result.matchedNixpkgsApp?.attr ?? "none")")
            } catch {
                dmgError = error.localizedDescription
                appendLog("Failed to inspect \(standardized.lastPathComponent): \(error.localizedDescription)")
            }
        }
    }

    func installFromDmg(_ inspection: DmgInspectionResult, strategy: DmgInstallStrategy) {
        guard let req = inspection.buildInstallRequest(strategy: strategy) else {
            dmgError = "Selected installation method is unavailable for \(inspection.fileName)."
            return
        }
        pendingDmgInspection = nil
        confirmInstall(req)
    }

    func openDmgInDiskImageMounter(_ inspection: DmgInspectionResult) {
        pendingDmgInspection = nil
        DmgDefaultHandler.openWithDiskImageMounter(inspection.dmgURL)
    }

    private func deleteSourceDmg(atPath path: String) {
        let url = URL(fileURLWithPath: path).standardizedFileURL
        guard url.pathExtension.lowercased() == "dmg",
              FileManager.default.fileExists(atPath: url.path) else { return }
        do {
            try FileManager.default.trashItem(at: url, resultingItemURL: nil)
            appendLog("Moved \(url.lastPathComponent) to Trash.")
        } catch {
            do {
                try FileManager.default.removeItem(at: url)
                appendLog("Deleted \(url.lastPathComponent).")
            } catch {
                appendLog("Could not delete \(url.lastPathComponent): \(error.localizedDescription)")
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

    // MARK: - Unified Input Classification, Deep Links & Search

    static func classifyInput(_ raw: String) -> DetectedInputIntent {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .empty }
        let lower = trimmed.lowercased()

        // Local .dmg path (pasted or dragged path string, including quoted or backslash-escaped paths)
        var unquoted = trimmed
        if (unquoted.hasPrefix("'") && unquoted.hasSuffix("'"))
            || (unquoted.hasPrefix("\"") && unquoted.hasSuffix("\"")),
           unquoted.count >= 2 {
            unquoted = String(unquoted.dropFirst().dropLast())
        }
        let unescaped = unquoted.replacingOccurrences(of: "\\ ", with: " ")
        let expandedPath = NSString(string: unescaped).expandingTildeInPath
        if expandedPath.lowercased().hasSuffix(".dmg"), FileManager.default.fileExists(atPath: expandedPath) {
            return .dmgFile(URL(fileURLWithPath: expandedPath))
        }
        if lower.hasPrefix("file://"), let fileURL = URL(string: trimmed),
           fileURL.isFileURL, fileURL.pathExtension.lowercased() == "dmg" {
            return .dmgFile(fileURL)
        }

        if lower.hasPrefix("nix-app-store://") {
            return .deepLink(trimmed)
        }

        if let (brewNames, isCask) = parseBrewCommandOrURL(trimmed) {
            return .brewFormula(trimmed, brewNames, isCask)
        }

        if lower.hasPrefix("github:")
            || lower.hasPrefix("gitlab:")
            || lower.hasPrefix("sourcehut:")
            || lower.hasPrefix("git+https://")
        {
            return .flakeRef(trimmed)
        }

        if lower.hasPrefix("https://github.com/") || lower.hasPrefix("http://github.com/") || lower.hasPrefix("github.com/") {
            if trimmed.contains("#") {
                return .flakeRef(trimmed)
            }
            return .githubRepo(trimmed)
        }

        if lower.hasPrefix("https://") || lower.hasPrefix("http://") {
            return .flakeRef(trimmed)
        }

        // Plain `owner/repo` shorthand (no spaces, single slash, valid characters)
        if !trimmed.contains(" ") && !trimmed.contains("#") {
            let parts = trimmed.split(separator: "/", omittingEmptySubsequences: false)
            if parts.count == 2 && !parts[0].isEmpty && !parts[1].isEmpty {
                let validChars = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "._-"))
                if parts[0].unicodeScalars.allSatisfy({ validChars.contains($0) })
                    && parts[1].unicodeScalars.allSatisfy({ validChars.contains($0) }) {
                    return .githubRepo(trimmed)
                }
            }
        }

        return .search(trimmed)
    }

    static func parseBrewCommandOrURL(_ raw: String) -> ([String], Bool)? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()

        if lower.hasPrefix("https://formulae.brew.sh/formula/") || lower.hasPrefix("http://formulae.brew.sh/formula/") {
            if let range = lower.range(of: "/formula/") {
                let rest = String(trimmed[range.upperBound...])
                    .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
                    .components(separatedBy: CharacterSet(charactersIn: "?#")).first ?? ""
                let leaf = rest.split(separator: "/").last.map(String.init) ?? rest
                if !leaf.isEmpty { return ([leaf], false) }
            }
            return nil
        }

        if lower.hasPrefix("https://formulae.brew.sh/cask/") || lower.hasPrefix("http://formulae.brew.sh/cask/") {
            if let range = lower.range(of: "/cask/") {
                let rest = String(trimmed[range.upperBound...])
                    .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
                    .components(separatedBy: CharacterSet(charactersIn: "?#")).first ?? ""
                let leaf = rest.split(separator: "/").last.map(String.init) ?? rest
                if !leaf.isEmpty { return ([leaf], true) }
            }
            return nil
        }

        let words = trimmed.split(whereSeparator: \.isWhitespace).map(String.init)
        guard words.count >= 3, words[0].lowercased() == "brew" else { return nil }
        let sub = words[1].lowercased()
        var isCask = false
        var startIdx = 2
        if sub == "cask", words.count >= 4, ["install", "reinstall"].contains(words[2].lowercased()) {
            isCask = true
            startIdx = 3
        } else if sub != "install" && sub != "reinstall" {
            return nil
        }

        var names: [String] = []
        let trimSet = CharacterSet(charactersIn: "\"',;")
        for i in startIdx..<words.count {
            let w = words[i]
            let lw = w.lowercased()
            if lw == "--cask" || lw == "--casks" || lw == "-c" {
                isCask = true
                continue
            }
            if lw == "--formula" || lw == "--formulae" {
                isCask = false
                continue
            }
            if w.hasPrefix("-") { continue }
            let clean = w.trimmingCharacters(in: trimSet)
            if !clean.isEmpty {
                names.append(clean)
            }
        }
        return names.isEmpty ? nil : (names, isCask)
    }

    func handleUnifiedInputChange() {
        inputActionError = nil
        debouncedSearchTask?.cancel()

        switch detectedInputIntent {
        case .empty:
            liveSearchResults = []
            searchError = nil
            isSearchingNixpkgs = false
        case .search(let q):
            let trimmed = q.trimmingCharacters(in: .whitespacesAndNewlines)
            guard trimmed.count >= 2 else {
                liveSearchResults = []
                searchError = nil
                return
            }
            debouncedSearchTask = Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 550_000_000)
                guard !Task.isCancelled, let self else { return }
                self.searchNixpkgsNow(queryOverride: trimmed)
            }
        case .dmgFile, .deepLink, .githubRepo, .flakeRef, .brewFormula:
            liveSearchResults = []
            searchError = nil
            isSearchingNixpkgs = false
        }
    }

    func submitUnifiedInput() {
        debouncedSearchTask?.cancel()
        inputActionError = nil
        switch detectedInputIntent {
        case .empty:
            return
        case .dmgFile(let url):
            unifiedInput = ""
            handleIncomingDmgFile(url)
        case .deepLink(let raw), .githubRepo(let raw), .flakeRef(let raw):
            isParsingInput = true
            Task {
                defer { isParsingInput = false }
                do {
                    let parsed = try await parseCustomInstallInput(raw, customName: "")
                    unifiedInput = ""
                    applyParsedLink(parsed)
                } catch {
                    inputActionError = error.localizedDescription
                }
            }
        case .brewFormula(let raw, let names, _):
            isParsingInput = true
            Task {
                defer { isParsingInput = false }
                do {
                    let (res, _) = try await queryCore.callDecoded(
                        BrewResolvePayload.self,
                        op: "resolve_brew_formulas",
                        params: ["config": configDict(), "input": raw]
                    )
                    if res.resolved.count == 1 && res.unresolved.isEmpty {
                        unifiedInput = ""
                        pendingInstallRequest = res.resolved[0]
                    } else if !res.resolved.isEmpty {
                        unifiedInput = ""
                        for req in res.resolved {
                            confirmInstall(req)
                        }
                        if !res.unresolved.isEmpty {
                            let missing = res.unresolved.joined(separator: ", ")
                            inputActionError = "Queued \(res.resolved.count) package(s) via Nix; no exact nixpkgs match for: \(missing)."
                        }
                    } else {
                        let fallbackQuery = names.first?.split(separator: "/").last.map(String.init) ?? names.first ?? ""
                        unifiedInput = fallbackQuery
                        if !fallbackQuery.isEmpty {
                            searchNixpkgsNow(queryOverride: fallbackQuery)
                        }
                        inputActionError = "No exact nixpkgs match for \"\(fallbackQuery)\"; showing nixpkgs search results."
                    }
                } catch {
                    inputActionError = error.localizedDescription
                }
            }
        case .search(let query):
            searchNixpkgsNow(queryOverride: query)
        }
    }

    func handleIncomingURL(_ url: URL) {
        if url.isFileURL && url.pathExtension.lowercased() == "dmg" {
            handleIncomingDmgFile(url)
            return
        }
        appendLog("Received deep link: \(url.absoluteString)")
        Task {
            do {
                let (parsed, _) = try await queryCore.callDecoded(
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
        let (parsed, _) = try await queryCore.callDecoded(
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
            isShowingSettings = false
            checkForUpdates()
        case "installed":
            isShowingSettings = false
        case "setup":
            openSetupChecklist()
        case "search":
            isShowingSettings = false
            unifiedInput = parsed.query ?? ""
            if !unifiedInput.isEmpty {
                searchNixpkgsNow(queryOverride: unifiedInput)
            }
        default:
            break
        }
    }

    func searchNixpkgsNow(queryOverride: String? = nil) {
        let query = (queryOverride ?? searchFilterText).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else {
            searchGeneration += 1
            liveSearchResults = []
            searchError = nil
            isSearchingNixpkgs = false
            return
        }
        guard envStatus.nixInstalled else {
            searchError = "Install Determinate Nix in Settings to search nixpkgs."
            return
        }
        searchGeneration += 1
        let generation = searchGeneration
        isSearchingNixpkgs = true
        searchError = nil

        Task {
            do {
                let (results, _) = try await queryCore.callDecoded(
                    [CatalogApp].self,
                    op: "search_nixpkgs",
                    params: ["config": configDict(), "query": query]
                )
                guard self.searchGeneration == generation else { return }
                isSearchingNixpkgs = false
                liveSearchResults = results
                if results.isEmpty {
                    searchError = "No nixpkgs packages matched \"\(query)\"."
                }
            } catch {
                guard self.searchGeneration == generation else { return }
                isSearchingNixpkgs = false
                searchError = error.localizedDescription
            }
        }
    }

    // MARK: - Operation Queue Engine

    func enqueue(_ op: QueuedOperation) {
        if activeTargetKeys.contains(op.targetKey) || queuedTargetKeys.contains(op.targetKey) {
            return
        }
        autoDismissTask?.cancel()
        queuedOperations.append(op)
        processQueueIfNeeded()
    }

    private func processQueueIfNeeded() {
        guard !isQueueRunnerActive else { return }
        guard !queuedOperations.isEmpty else { return }
        isQueueRunnerActive = true

        Task { @MainActor [weak self] in
            guard let self else { return }
            defer {
                self.isQueueRunnerActive = false
                self.activeOperations = []
                self.scheduleAutoDismissIfIdle()
            }

            var pendingRestart: ManagedRelaunch?
            while !self.queuedOperations.isEmpty {
                let next = self.queuedOperations.removeFirst()

                // Coalesce all pending standalone migrations into a single darwin-rebuild switch!
                if case .migrateStandalone(let firstCandidate) = next.kind {
                    var batchOps: [QueuedOperation] = [next]
                    var batchCandidates: [StandaloneAppCandidate] = [firstCandidate]
                    var remaining: [QueuedOperation] = []
                    for pending in self.queuedOperations {
                        if case .migrateStandalone(let cand) = pending.kind {
                            batchOps.append(pending)
                            batchCandidates.append(cand)
                        } else {
                            remaining.append(pending)
                        }
                    }
                    self.queuedOperations = remaining
                    self.activeOperations = batchOps
                    await self.executeMigrateBatch(batchCandidates)
                } else if case .migrateHomebrew(let firstPkg) = next.kind {
                    var batchOps: [QueuedOperation] = [next]
                    var batchPkgs: [HomebrewPackage] = [firstPkg]
                    var remaining: [QueuedOperation] = []
                    for pending in self.queuedOperations {
                        if case .migrateHomebrew(let pkg) = pending.kind {
                            batchOps.append(pending)
                            batchPkgs.append(pkg)
                        } else {
                            remaining.append(pending)
                        }
                    }
                    self.queuedOperations = remaining
                    self.activeOperations = batchOps
                    await self.executeMigrateHomebrewBatch(batchPkgs)
                } else {
                    self.activeOperations = [next]
                    let running: [ManagedRelaunch]
                    switch next.kind {
                    case .updateAll, .updateInput, .updateGithub:
                        running = ManagedRelaunch.capture()
                    default:
                        running = []
                    }
                    await self.executeSingleOperation(next)
                    if case .succeeded = self.phase {
                        for app in running where app.changed {
                            if app.running.processIdentifier == ProcessInfo.processInfo.processIdentifier {
                                pendingRestart = app
                            } else {
                                await app.restart(log: self.appendLog)
                            }
                        }
                    }
                }

                self.activeOperations = []
            }

            if let pendingRestart, pendingRestart.changed {
                do {
                    try pendingRestart.scheduleStoreRestart()
                    self.shutdownWorkers()
                    NSApp.terminate(nil)
                } catch {
                    self.appendLog("Reopen Nix App Store manually. \(error.localizedDescription)")
                }
            }
        }
    }

    private func executeMigrateBatch(_ candidates: [StandaloneAppCandidate]) async {
        guard !candidates.isEmpty else { return }
        let label = candidates.count == 1
            ? candidates[0].catalogName
            : "\(candidates.count) apps"
        phase = .installing(label)
        appendLog("Moving \(label) into Nix App Store...")

        let itemsPayload: [[String: Any]] = candidates.map { c in
            [
                "nixpkgsAttr": c.catalogAttr,
                "displayName": c.catalogName,
                "standalonePath": c.bundlePath,
                "description": c.summary
            ]
        }

        do {
            let (state, msg) = try await core.callDecoded(
                CoreStatePayload.self,
                op: "batch_migrate_standalone_to_nix",
                params: ["config": configDict(), "items": itemsPayload]
            )
            applyStatePayload(state, initial: false)
            phase = .succeeded(msg)
            await NotificationManager.shared.notifyOperationFinished(
                title: candidates.count == 1 ? "Moved \(candidates[0].catalogName) to Nix" : "Moved \(candidates.count) apps to Nix",
                message: "Old standalone copies were moved to Trash."
            )
        } catch {
            phase = .failed(error.localizedDescription)
            appendLog("Migration to Nix failed: \(error.localizedDescription)")
            await refreshLocalStateAsync()
        }
    }

    private func executeMigrateHomebrewBatch(_ pkgs: [HomebrewPackage]) async {
        guard !pkgs.isEmpty else { return }
        let label = pkgs.count == 1 ? pkgs[0].name : "\(pkgs.count) Homebrew packages"
        phase = .installing(label)
        appendLog("Moving \(label) from Homebrew into Nix App Store...")

        let itemsPayload: [[String: Any]] = pkgs.map { p in
            [
                "brewName": p.name,
                "isCask": p.isCask,
                "nixpkgsAttr": p.nixpkgsAttr,
                "displayName": p.displayName,
                "description": p.summary
            ]
        }

        do {
            let (state, msg) = try await core.callDecoded(
                CoreStatePayload.self,
                op: "batch_migrate_homebrew_to_nix",
                params: ["config": configDict(), "items": itemsPayload]
            )
            applyStatePayload(state, initial: false)
            if homebrew.installed && !homebrew.packages.isEmpty {
                scanHomebrewWithNixpkgs()
            }
            phase = .succeeded(msg)
            await NotificationManager.shared.notifyOperationFinished(
                title: pkgs.count == 1 ? "Moved \(pkgs[0].name) to Nix" : "Moved \(pkgs.count) Homebrew packages to Nix",
                message: "Installed via Nix and uninstalled from Homebrew."
            )
        } catch {
            phase = .failed(error.localizedDescription)
            appendLog("Homebrew migration failed: \(error.localizedDescription)")
            await refreshLocalStateAsync()
        }
    }

    private func executeSingleOperation(_ op: QueuedOperation) async {
        switch op.kind {
        case .migrateStandalone(let cand):
            await executeMigrateBatch([cand])

        case .migrateHomebrew(let pkg):
            await executeMigrateHomebrewBatch([pkg])

        case .removeHomebrewPackage(let pkg):
            phase = .removing(pkg.name)
            appendLog("Removing \(pkg.name) from Homebrew...")
            do {
                let (state, msg) = try await core.callDecoded(
                    CoreStatePayload.self,
                    op: "uninstall_homebrew_package",
                    params: ["config": configDict(), "brewName": pkg.name, "isCask": pkg.isCask]
                )
                applyStatePayload(state, initial: false)
                if homebrew.installed && !homebrew.packages.isEmpty {
                    scanHomebrewWithNixpkgs()
                }
                phase = .succeeded(msg)
            } catch {
                phase = .failed(error.localizedDescription)
                appendLog("Remove from Homebrew failed: \(error.localizedDescription)")
                await refreshLocalStateAsync()
            }

        case .adoptHomebrewInNix:
            phase = .updating("Homebrew")
            appendLog("Adopting Homebrew declaratively into Nix flake...")
            do {
                let (state, msg) = try await core.callDecoded(
                    CoreStatePayload.self,
                    op: "adopt_homebrew_in_nix",
                    params: ["config": configDict()]
                )
                applyStatePayload(state, initial: false)
                phase = .succeeded(msg)
            } catch {
                phase = .failed(error.localizedDescription)
                appendLog("Move Homebrew to Nix failed: \(error.localizedDescription)")
                await refreshLocalStateAsync()
            }

        case .uninstallHomebrew:
            phase = .removing("Homebrew")
            appendLog("Uninstalling Homebrew...")
            do {
                let (state, msg) = try await core.callDecoded(
                    CoreStatePayload.self,
                    op: "uninstall_homebrew",
                    params: ["config": configDict()]
                )
                applyStatePayload(state, initial: false)
                phase = .succeeded(msg)
                await NotificationManager.shared.notifyOperationFinished(
                    title: "Homebrew Removed",
                    message: "Homebrew has been uninstalled from your Mac."
                )
            } catch {
                phase = .failed(error.localizedDescription)
                appendLog("Uninstall Homebrew failed: \(error.localizedDescription)")
                await refreshLocalStateAsync()
            }

        case .install(let request):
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
            if let v = request.assetUrl { params["assetUrl"] = v }
            if let v = request.assetSha256 { params["assetSha256"] = v }
            if let v = request.releaseVersion { params["releaseVersion"] = v }
            if let v = request.localDmgPath { params["localDmgPath"] = v }
            if let v = request.description { params["description"] = v }
            if let v = request.sourceUrl { params["sourceUrl"] = v }

            do {
                let (state, msg) = try await core.callDecoded(CoreStatePayload.self, op: "install_app", params: params)
                if let sourceDmgPath = request.sourceDmgPath, !sourceDmgPath.isEmpty {
                    deleteSourceDmg(atPath: sourceDmgPath)
                }
                applyStatePayload(state, initial: false)
                phase = .succeeded(msg)
                await NotificationManager.shared.notifyOperationFinished(
                    title: "Installed \(request.displayName)",
                    message: "\(request.displayName) is now ready in your Applications."
                )
            } catch {
                phase = .failed(error.localizedDescription)
                appendLog("Install failed: \(error.localizedDescription)")
                await refreshLocalStateAsync()
            }

        case .remove(let entry):
            phase = .removing(entry.name)
            appendLog("Removing \(entry.name)...")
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
                await refreshLocalStateAsync()
            }

        case .trashDuplicate(let dup):
            phase = .removing("duplicate \(dup.appName)")
            appendLog("Moving duplicate \(dup.standalonePath) to Trash...")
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

        case .trashAllDuplicates:
            phase = .removing("duplicate apps")
            appendLog("Moving duplicate standalone apps to Trash...")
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

        case .moveToApplications(let request):
            phase = .updating(request.entry.name)
            appendLog("Moving \(request.entry.name) to /Applications and removing from Nix App Store...")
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

        case .keepStandalone(let dup):
            phase = .removing(dup.appName)
            appendLog("Keeping \(dup.standalonePath) and removing \(dup.appName) from Nix App Store...")
            do {
                let (state, msg) = try await core.callDecoded(
                    CoreStatePayload.self,
                    op: "keep_standalone_app",
                    params: ["config": configDict(), "id": dup.manifestEntryID]
                )
                applyStatePayload(state, initial: false)
                phase = .succeeded(msg)
            } catch {
                phase = .failed(error.localizedDescription)
                appendLog("Keep standalone failed: \(error.localizedDescription)")
                await refreshLocalStateAsync()
            }

        case .checkUpdates:
            checkStoreUpdate()
            phase = .checking
            latestLogLine = "Checking for updates in \(config.flakePath)..."
            appendLog("Checking for updates in \(config.flakePath)...")
            do {
                let (result, _) = try await core.callDecoded(
                    CheckResult.self,
                    op: "check_updates",
                    params: ["config": configDict()]
                )
                checkResult = result
                updateDockBadge()
                await refreshLocalStateAsync()
                if result.hasAnyUpdate {
                    let msg: String
                    if result.totalUpdateCount > 0 {
                        msg = "Found \(result.totalUpdateCount) update\(result.totalUpdateCount == 1 ? "" : "s")."
                    } else if !result.flakeInputUpdates.isEmpty {
                        let direct = result.flakeInputUpdates.filter(\.isDirect)
                        let preview = direct.isEmpty ? result.flakeInputUpdates : direct
                        let names = preview.prefix(3).map(\.resolvedTitle).joined(separator: ", ")
                        let extra = result.flakeInputUpdates.count - min(preview.count, 3)
                        msg = extra > 0
                            ? "Flake updates available: \(names), and \(extra) more."
                            : "Flake updates available: \(names)."
                    } else {
                        msg = "Flake inputs have newer revisions."
                    }
                    phase = .succeeded(msg)
                    appendLog(msg)
                } else {
                    phase = .succeeded("All apps are up to date.")
                    appendLog("Everything is up to date.")
                }
            } catch {
                phase = .failed(error.localizedDescription)
                appendLog("Check failed: \(error.localizedDescription)")
            }

        case .updateAll:
            phase = .updating("all apps")
            appendLog("Starting Update All...")
            let extIDs = checkResult?.externalSources.filter(\.hasAnyUpdate).map(\.sourceID) ?? []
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

        case .updateInput(let inputName, let displayName, _, let isStore):
            phase = .updating(displayName)
            appendLog("Updating \(displayName) (input: \(inputName))...")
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
                    storeUpdate.message = "Nix configuration applied."
                }
                phase = .succeeded(msg)
            } catch {
                phase = .failed(error.localizedDescription)
                appendLog("Update failed: \(error.localizedDescription)")
            }

        case .updateGithub(let entryID, let displayName):
            phase = .updating(displayName)
            appendLog("Updating GitHub release app \(displayName)...")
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

        case .updateExternal(let source, let removal):
            phase = removal.map { .removing($0.name) } ?? .updating(source.name)
            appendLog(op.title)
            var edit: ToolRemoval.Edit?
            do {
                if let removal {
                    guard externalSources.contains(source) else {
                        throw ToolRemoval.Failure("Source changed. Refresh and retry.")
                    }
                    let nix = config.nixBin
                    edit = try await Task.detached {
                        try removal.prepare(nix: nix)
                    }.value
                }
                let (refreshed, msg) = try await core.callDecoded(
                    CheckResult.self,
                    op: "update_external",
                    params: ["config": configDict(), "sourceId": source.id]
                )
                checkResult = refreshed
                updateDockBadge()
                await refreshLocalStateAsync()
                if let removal {
                    guard let checked = refreshed.externalSources.first(where: { $0.sourceID == source.id }),
                          checked.errorMessage?.isEmpty != false else {
                        phase = .failed("Rebuilt \(source.name), but could not verify removal. Check for updates again.")
                        return
                    }
                    if checked.packages.contains(where: { $0.pname == removal.name && $0.isInstalled }) {
                        phase = .failed("\(removal.name) is still referenced by the rebuilt profile.")
                        return
                    }
                }
                let result = removal.map { "Removed \($0.name) from \(source.name)." } ?? msg
                phase = .succeeded(result)
                await NotificationManager.shared.notifyOperationFinished(
                    title: removal.map { "Removed \($0.name)" } ?? "Updated \(source.name)",
                    message: removal == nil ? "The external Nix installation is now up to date." : result
                )
            } catch {
                var message = error.localizedDescription
                if let edit {
                    do { try edit.rollback() }
                    catch { message += " Rollback failed: \(error.localizedDescription)" }
                }
                phase = .failed(message)
                appendLog("External update failed: \(message)")
            }

        case .installDeterminateNix:
            phase = .bootstrapping("Determinate Nix")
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

        case .initFlake:
            phase = .bootstrapping("Nix App Store flake")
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

        case .bootstrapNixDarwin:
            phase = .bootstrapping("nix-darwin")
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

    // MARK: - Public Action Dispatchers (Queue-backed)

    func promptInstall(catalogApp: CatalogApp) {
        let req = InstallRequest(
            displayName: catalogApp.name,
            kind: .nixpkgs,
            targetSummary: "nixpkgs#\(catalogApp.attr)",
            isThirdParty: false,
            nixpkgsAttr: catalogApp.attr,
            description: catalogApp.summary
        )
        confirmInstall(req)
    }

    func confirmInstall(_ request: InstallRequest) {
        pendingInstallRequest = nil
        enqueue(QueuedOperation(
            targetKey: request.nixpkgsAttr ?? request.id,
            title: "Installing \(request.displayName)",
            shortLabel: request.displayName,
            kind: .install(request)
        ))
    }

    func confirmRemove(_ entry: StoreAppEntry) {
        pendingRemovalEntry = nil
        enqueue(QueuedOperation(
            targetKey: entry.id,
            title: "Removing \(entry.name)",
            shortLabel: entry.name,
            kind: .remove(entry)
        ))
    }

    func trashDuplicate(_ dup: DuplicateAppInfo) {
        enqueue(QueuedOperation(
            targetKey: dup.id,
            title: "Trashing duplicate \(dup.appName)",
            shortLabel: dup.appName,
            kind: .trashDuplicate(dup)
        ))
    }

    func trashAllDuplicates() {
        guard !duplicates.isEmpty else { return }
        enqueue(QueuedOperation(
            targetKey: "trash-all-duplicates",
            title: "Trashing duplicate apps",
            shortLabel: "Duplicates",
            kind: .trashAllDuplicates
        ))
    }

    func confirmMoveToApplications(_ request: MoveToApplicationsRequest) {
        pendingMoveToApplications = nil
        enqueue(QueuedOperation(
            targetKey: request.entry.id,
            title: "Moving \(request.entry.name) to /Applications",
            shortLabel: request.entry.name,
            kind: .moveToApplications(request)
        ))
    }

    func confirmKeepStandalone(_ dup: DuplicateAppInfo) {
        pendingKeepStandalone = nil
        enqueue(QueuedOperation(
            targetKey: dup.manifestEntryID,
            title: "Keeping standalone \(dup.appName)",
            shortLabel: dup.appName,
            kind: .keepStandalone(dup)
        ))
    }

    /// One-click non-blocking migration into Nix (queues cleanly and coalesces into a single rebuild).
    func migrateStandaloneToNix(_ candidate: StandaloneAppCandidate) {
        enqueue(QueuedOperation(
            targetKey: candidate.id,
            title: "Moving \(candidate.catalogName) to Nix",
            shortLabel: candidate.catalogName,
            kind: .migrateStandalone(candidate)
        ))
    }

    func migrateAllStandaloneToNix() {
        for cand in migratableStandaloneApps {
            migrateStandaloneToNix(cand)
        }
    }

    func migrateHomebrewPackageToNix(_ pkg: HomebrewPackage) {
        guard pkg.canMoveToNix else { return }
        enqueue(QueuedOperation(
            targetKey: pkg.id,
            title: "Moving \(pkg.name) to Nix",
            shortLabel: pkg.name,
            kind: .migrateHomebrew(pkg)
        ))
    }

    func migrateAllHomebrewToNix() {
        for pkg in homebrew.migratablePackages {
            migrateHomebrewPackageToNix(pkg)
        }
    }

    func removeDuplicateHomebrewPackage(_ pkg: HomebrewPackage) {
        enqueue(QueuedOperation(
            targetKey: pkg.id,
            title: "Removing \(pkg.name) from Homebrew",
            shortLabel: pkg.name,
            kind: .removeHomebrewPackage(pkg)
        ))
    }

    func adoptHomebrewInNix() {
        enqueue(QueuedOperation(
            targetKey: "adopt-homebrew",
            title: "Moving Homebrew to Nix",
            shortLabel: "Homebrew",
            kind: .adoptHomebrewInNix
        ))
    }

    func uninstallHomebrew() {
        enqueue(QueuedOperation(
            targetKey: "uninstall-homebrew",
            title: "Deleting Homebrew",
            shortLabel: "Homebrew",
            kind: .uninstallHomebrew
        ))
    }

    func checkStoreUpdate() {
        guard !storeUpdate.checking else { return }
        storeUpdate.checking = true
        storeUpdate.action = nil
        storeUpdate.message = "Checking for app updates…"

        Task {
            defer {
                storeUpdate.checking = false
                updateDockBadge()
            }
            do {
                let (reply, _) = try await queryCore.callDecoded(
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
                        storeUpdate.message = "\(cur) → \(avail) available"
                    } else {
                        storeUpdate.action = nil
                        storeUpdate.message = "v\(cur) · Up to date"
                    }
                } else if reply.channel == "nix" {
                    if reply.managed == true, let inp = reply.input, !inp.isEmpty {
                        storeUpdate.action = .updateInput(input: inp)
                        storeUpdate.message = "v\(cur) · Flake input: \(inp)"
                    } else {
                        storeUpdate.action = nil
                        storeUpdate.message = "v\(cur) · Managed by Nix"
                    }
                }
            } catch {
                storeUpdate.checked = true
                storeUpdate.message = error.localizedDescription
            }
        }
    }

    func applyStoreUpdate() {
        guard let action = storeUpdate.action else { return }
        switch action {
        case .updateInput(let input):
            updateSingleInput(input, displayName: "Nix App Store", targetID: "self-store", isStore: true)
        case .restart(let version):
            guard !isBusy else { return }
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
                    setFailedPhase(error.localizedDescription)
                }
            }
        }
    }

    func checkForUpdates() {
        enqueue(QueuedOperation(
            targetKey: "check-updates",
            title: "Checking for updates",
            shortLabel: "Updates",
            kind: .checkUpdates
        ))
    }

    func updateAll() {
        enqueue(QueuedOperation(
            targetKey: "update-all",
            title: "Updating all apps",
            shortLabel: "All apps",
            kind: .updateAll
        ))
    }

    func updateSingleInput(_ inputName: String, displayName: String, targetID: String? = nil, isStore: Bool = false) {
        let key = targetID ?? inputName
        enqueue(QueuedOperation(
            targetKey: key,
            title: "Updating \(displayName)",
            shortLabel: displayName,
            kind: .updateInput(inputName: inputName, displayName: displayName, targetID: key, isStore: isStore)
        ))
    }

    func updateGithubApp(entryID: String, displayName: String) {
        enqueue(QueuedOperation(
            targetKey: entryID,
            title: "Updating \(displayName)",
            shortLabel: displayName,
            kind: .updateGithub(entryID: entryID, displayName: displayName)
        ))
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
                setFailedPhase(error.localizedDescription)
            }
        }
    }

    func removeTool(_ tool: ToolRemoval) {
        enqueue(QueuedOperation(
            targetKey: tool.source.id,
            title: "Removing \(tool.name)",
            shortLabel: tool.name,
            kind: .updateExternal(tool.source, removal: tool)
        ))
    }

    func updateExternalSource(_ source: ExternalPackageSource) {
        enqueue(QueuedOperation(
            targetKey: source.id,
            title: "Updating \(source.name)",
            shortLabel: source.name,
            kind: .updateExternal(source)
        ))
    }

    // MARK: - Setup & Bootstrap

    func installDeterminateNix() {
        enqueue(QueuedOperation(
            targetKey: "install-determinate-nix",
            title: "Installing Determinate Nix",
            shortLabel: "Determinate Nix",
            kind: .installDeterminateNix
        ))
    }

    func initializeManagedFlakeOnly() {
        enqueue(QueuedOperation(
            targetKey: "init-flake",
            title: "Initializing Nix App Store flake",
            shortLabel: "Flake",
            kind: .initFlake
        ))
    }

    func bootstrapNixDarwin() {
        enqueue(QueuedOperation(
            targetKey: "bootstrap-nix-darwin",
            title: "Bootstrapping nix-darwin",
            shortLabel: "nix-darwin",
            kind: .bootstrapNixDarwin
        ))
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
                setSuccessPhase(msg)
                appendLog(msg)
            } catch {
                setFailedPhase(error.localizedDescription)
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
                setFailedPhase(error.localizedDescription)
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
