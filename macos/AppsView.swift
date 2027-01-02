import AppKit
import SwiftUI

enum InstalledFilterMode: String, CaseIterable, Identifiable {
    case all = "All"
    case nixFlakes = "Nix Flakes"
    case nixGitHubURLs = "Nix GitHub URLs"
    case nativeDMGs = "Native DMGs"
    case homebrew = "Homebrew"
    case installedBinaries = "Installed Binaries"

    var id: String { rawValue }
}

private final class AppsViewState: ObservableObject {
    @Published var filterMode: InstalledFilterMode = .all
}

private enum UnifiedAppRowItem: Identifiable {
    case selfStoreUpdate
    case lockfileNotice
    case manifest(StoreAppEntry)
    case standalone(StandaloneAppCandidate)
    case homebrew(HomebrewPackage)
    case external(source: ExternalPackageSource, pkg: ExternalSourcePackage)
    case externalPending(ExternalPackageSource, errorMessage: String?)
    case evaluated(AppUpdateItem)
    case flakeInput(FlakeInputUpdate)

    var id: String {
        switch self {
        case .selfStoreUpdate:
            return "self-store-update"
        case .lockfileNotice:
            return "lockfile-notice"
        case .manifest(let entry):
            return "manifest:\(entry.id)"
        case .standalone(let cand):
            return "standalone:\(cand.id)"
        case .homebrew(let pkg):
            return "brew:\(pkg.id)"
        case .external(_, let pkg):
            return "ext:\(pkg.id)"
        case .externalPending(let source, _):
            return "ext-pending:\(source.id)"
        case .evaluated(let item):
            return "eval:\(item.id)"
        case .flakeInput(let input):
            return "input:\(input.id)"
        }
    }

    var sortName: String {
        switch self {
        case .selfStoreUpdate:
            return "Nix App Store"
        case .lockfileNotice:
            return "System flake lock"
        case .manifest(let entry):
            return entry.name
        case .standalone(let cand):
            return cand.appName
        case .homebrew(let pkg):
            return pkg.name
        case .external(_, let pkg):
            return pkg.pname
        case .externalPending(let source, _):
            return source.name
        case .evaluated(let item):
            return item.pname
        case .flakeInput(let input):
            return input.resolvedTitle
        }
    }
}

private enum UnifiedInputAppearance {
    static func leadingSymbol(for intent: DetectedInputIntent) -> String {
        switch intent {
        case .empty, .search: return "magnifyingglass"
        case .githubRepo: return "arrow.down.circle.fill"
        case .flakeRef: return "link.circle.fill"
        case .deepLink: return "bolt.circle.fill"
        case .dmgFile: return "externaldrive.fill"
        case .brewFormula: return "mug.fill"
        }
    }

    static func accentColor(for intent: DetectedInputIntent) -> Color {
        switch intent {
        case .empty, .search: return .secondary
        case .githubRepo, .deepLink, .dmgFile: return .accentColor
        case .flakeRef: return .purple
        case .brewFormula: return .orange
        }
    }

    static func actionTitle(for intent: DetectedInputIntent) -> String? {
        switch intent {
        case .empty: return nil
        case .search: return "Search"
        case .githubRepo: return "Install Release"
        case .flakeRef: return "Install Flake"
        case .deepLink: return "Open Link"
        case .dmgFile: return "Inspect .dmg"
        case .brewFormula: return "Install via Nix"
        }
    }

    static func detectedHint(for intent: DetectedInputIntent) -> String? {
        switch intent {
        case .empty:
            return nil
        case .search:
            return nil
        case .githubRepo(let raw):
            return "Detected GitHub Release repository (\(raw)) · Press Return to inspect and install."
        case .flakeRef(let raw):
            return "Detected Nix flake reference (\(raw)) · Press Return to install."
        case .deepLink:
            return "Detected nix-app-store:// deep link · Press Return to open."
        case .dmgFile(let url):
            return "Detected disk image \(url.lastPathComponent) · Press Return to inspect and install."
        case .brewFormula(_, let names, let isCask):
            let kind = isCask ? "cask" : "formula"
            let joined = names.joined(separator: ", ")
            return "Detected Homebrew \(kind) (\(joined)) · Press Return to install declaratively via Nix instead of Homebrew."
        }
    }
}

struct UnifiedInputToolbarField: View {
    @ObservedObject var viewModel: StoreViewModel
    @FocusState private var isInputFocused: Bool

    private var intent: DetectedInputIntent { viewModel.detectedInputIntent }

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: UnifiedInputAppearance.leadingSymbol(for: intent))
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(UnifiedInputAppearance.accentColor(for: intent))
                .frame(width: 16)

            TextField(
                "Search nixpkgs, GitHub, Flake URL, brew…",
                text: $viewModel.unifiedInput
            )
            .textFieldStyle(.plain)
            .font(.system(size: 13))
            .focused($isInputFocused)
            .onSubmit {
                viewModel.submitUnifiedInput()
            }
            .onChange(of: viewModel.unifiedInput) { _, _ in
                viewModel.handleUnifiedInputChange()
            }

            if viewModel.isSearchingNixpkgs || viewModel.isParsingInput {
                ProgressView()
                    .controlSize(.small)
            }

            if !viewModel.unifiedInput.isEmpty {
                if let actionTitle = UnifiedInputAppearance.actionTitle(for: intent) {
                    Button(actionTitle) {
                        viewModel.submitUnifiedInput()
                    }
                    .buttonStyle(
                        TintedCapsuleButtonStyle(
                            tint: UnifiedInputAppearance.accentColor(for: intent),
                            variant: .accent,
                            compact: true
                        )
                    )
                    .disabled(viewModel.isParsingInput)
                }

                Button {
                    viewModel.unifiedInput = ""
                    viewModel.liveSearchResults = []
                    viewModel.searchError = nil
                    viewModel.inputActionError = nil
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 13))
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
                .help("Clear")
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .frame(width: 300)
        .liquidGlassSurface(cornerRadius: 12, interactive: true)
        .help(inputHelpText)
        .onReceive(NotificationCenter.default.publisher(for: .focusUnifiedInput)) { _ in
            isInputFocused = true
        }
    }

    private var inputHelpText: String {
        if let err = viewModel.inputActionError { return err }
        if let hint = UnifiedInputAppearance.detectedHint(for: intent) { return hint }
        return "Search nixpkgs, paste a brew command / GitHub / Flake URL, or drop a .dmg…"
    }
}

struct AppsView: View {
    @ObservedObject var viewModel: StoreViewModel
    @State private var pendingToolRemoval: ToolRemoval?
    @StateObject private var state = AppsViewState()

    private let appColumns = [
        GridItem(.adaptive(minimum: 320, maximum: 460), spacing: 24)
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                inputFeedbackBanner

                if !viewModel.envStatus.isReady {
                    setupReminderBanner
                }

                if showSearchResultsSection {
                    nixpkgsSearchResultsSection
                }

                if !viewModel.duplicates.isEmpty {
                    duplicatesBanner
                }

                unifiedAppsSection
            }
            .padding(.horizontal, 24)
            .padding(.top, 10)
            .padding(.bottom, 84)
        }
        .softScrollEdgeEffects()
        .sheet(item: $pendingToolRemoval) { tool in
            VStack(alignment: .leading, spacing: 12) {
                Text("Remove \(tool.name)?").font(.headline)
                Text("This will edit \(sourceFileName(tool.source)) and rebuild \(tool.source.name).")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 20) {
                    Spacer()
                    Button("Cancel") { pendingToolRemoval = nil }
                        .foregroundStyle(.gray)
                        .keyboardShortcut(.cancelAction)
                    Button("Remove", role: .destructive) {
                        pendingToolRemoval = nil
                        viewModel.removeTool(tool)
                    }
                    .foregroundStyle(.red)
                    .disabled(viewModel.isActive(targetKey: tool.source.id) || viewModel.isQueued(targetKey: tool.source.id))
                }
                .buttonStyle(.plain)
                .padding(.top, 8)
            }
            .padding(24)
            .frame(width: 350)
        }
        .modifier(StoreToolbarModifier(updateCount: visibleUpdateCount, viewModel: viewModel))
    }

    // MARK: - Unified Smart Input Feedback

    @ViewBuilder
    private var inputFeedbackBanner: some View {
        if let err = viewModel.inputActionError {
            Label(err, systemImage: "exclamationmark.triangle.fill")
                .font(.caption)
                .foregroundColor(.red)
                .padding(.leading, 4)
        } else if let hint = inputDetectedHint {
            HStack(spacing: 6) {
                Image(systemName: "sparkle")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(inputAccentColor)
                Text(hint)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            .padding(.leading, 4)
        }
    }

    private var inputAccentColor: Color {
        UnifiedInputAppearance.accentColor(for: viewModel.detectedInputIntent)
    }

    private var inputDetectedHint: String? {
        UnifiedInputAppearance.detectedHint(for: viewModel.detectedInputIntent)
    }

    // MARK: - Setup Reminder

    private var setupReminderBanner: some View {
        HStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.title3)
                .foregroundColor(.orange)
            VStack(alignment: .leading, spacing: 2) {
                Text("Finish setting up Nix App Store")
                    .font(.headline)
                Text("Install Determinate Nix and bootstrap nix-darwin in Settings before installing apps.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            Spacer()
            Button("Open Setup Checklist") {
                viewModel.openSetupChecklist()
            }
            .buttonStyle(TintedCapsuleButtonStyle(variant: .accent, compact: true))
        }
        .padding(14)
        .translucentSurface(cornerRadius: 14, tint: .orange)
    }

    // MARK: - Live nixpkgs Search Results

    private var showSearchResultsSection: Bool {
        if case .search(let q) = viewModel.detectedInputIntent, !q.isEmpty {
            return viewModel.isSearchingNixpkgs
                || !viewModel.liveSearchResults.isEmpty
                || viewModel.searchError != nil
        }
        return false
    }

    private var nixpkgsSearchResultsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text(
                    viewModel.isSearchingNixpkgs
                        ? "Searching nixpkgs…"
                        : "nixpkgs Results (\(viewModel.liveSearchResults.count))"
                )
                .font(.subheadline.weight(.semibold))
                .foregroundColor(.secondary)
                Spacer()
                if !viewModel.liveSearchResults.isEmpty {
                    Button("Clear") {
                        viewModel.liveSearchResults = []
                        viewModel.searchError = nil
                    }
                    .buttonStyle(.plain)
                    .font(.caption.weight(.medium))
                    .foregroundColor(.secondary)
                }
            }
            Divider()

            if viewModel.isSearchingNixpkgs && viewModel.liveSearchResults.isEmpty {
                HStack(spacing: 10) {
                    ProgressView().controlSize(.small)
                    Text("Searching nixpkgs for \"\(viewModel.searchFilterText)\"…")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
                .padding(.vertical, 8)
            } else if let searchError = viewModel.searchError, viewModel.liveSearchResults.isEmpty {
                Label(searchError, systemImage: "info.circle")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .padding(.vertical, 4)
            } else {
                LazyVGrid(columns: appColumns, alignment: .leading, spacing: 20) {
                    ForEach(viewModel.liveSearchResults) { app in
                        searchResultCard(app)
                    }
                }
            }
        }
    }

    private func searchResultCard(_ app: CatalogApp) -> some View {
        let installed = viewModel.isInstalled(attr: app.attr)
        let bundle = viewModel.bundlePath(forAttr: app.attr, name: app.name)
        let isInstalling = viewModel.isActive(targetKey: app.attr)
        let isQueued = viewModel.isQueued(targetKey: app.attr)

        return HStack(alignment: .center, spacing: 12) {
            AppIconView(
                cacheKey: app.id,
                bundlePath: bundle,
                iconUrls: app.iconUrls ?? [],
                fallbackSymbol: app.resolvedSymbol,
                size: 48
            )

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(app.name)
                        .font(.system(size: 14, weight: .semibold))
                        .lineLimit(1)
                    if let ver = app.version, !ver.isEmpty {
                        Text("v\(ver)")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                }
                Text(app.summary.isEmpty ? "nixpkgs#\(app.attr)" : app.summary)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 8)

            if installed {
                if let bundle {
                    Button("Open") {
                        viewModel.openApp(at: bundle)
                    }
                    .buttonStyle(TintedCapsuleButtonStyle(variant: .accent))
                } else {
                    HStack(spacing: 4) {
                        Image(systemName: "checkmark")
                            .font(.system(size: 11, weight: .bold))
                        Text("Installed")
                            .font(.system(size: 12.5, weight: .semibold))
                    }
                    .foregroundColor(.green)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Color.green.opacity(0.14)))
                }
            } else if isInstalling {
                Button {} label: {
                    HStack(spacing: 5) {
                        ProgressView().controlSize(.mini)
                        Text("Installing…")
                    }
                }
                .buttonStyle(TintedCapsuleButtonStyle(variant: .accent))
                .disabled(true)
            } else if isQueued {
                Button {
                    viewModel.cancelQueuedOperation(targetKey: app.attr)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "clock")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text("Queued")
                    }
                }
                .buttonStyle(TintedCapsuleButtonStyle(variant: .queued))
                .help("Click to remove from queue")
            } else {
                Button {
                    viewModel.promptInstall(catalogApp: app)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.down")
                            .font(.system(size: 11, weight: .bold))
                        Text("Install")
                    }
                }
                .buttonStyle(TintedCapsuleButtonStyle(variant: .accent))
            }
        }
        .padding(.vertical, 4)
        .help("nixpkgs#\(app.attr)")
    }

    // MARK: - Unified Apps List

    private var hasSearchQuery: Bool {
        !viewModel.searchFilterText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var filteredManifestApps: [StoreAppEntry] {
        let query = viewModel.searchFilterText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return viewModel.manifest.apps }
        return viewModel.manifest.apps.filter {
            $0.name.lowercased().contains(query) || $0.sourceSummary.lowercased().contains(query)
        }
    }

    private var filteredExternalSources: [(source: ExternalPackageSource, result: ExternalSourceCheckResult?)] {
        let query = viewModel.searchFilterText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let sources = viewModel.externalSources.map { source in
            (source, viewModel.checkResult?.externalSources.first { $0.sourceID == source.id })
        }
        guard !query.isEmpty else {
            return sources.filter { _, result in
                result?.packages.contains(where: \.isInstalled) ?? true
            }
        }
        return sources.filter { source, result in
            source.name.lowercased().contains(query)
                || source.sourceSummary.lowercased().contains(query)
                || (result?.packages.contains { $0.isInstalled && $0.pname.lowercased().contains(query) } ?? false)
        }
    }

    private var filteredMigratableApps: [StandaloneAppCandidate] {
        let query = viewModel.searchFilterText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return viewModel.migratableStandaloneApps }
        return viewModel.migratableStandaloneApps.filter {
            $0.appName.lowercased().contains(query)
                || $0.catalogName.lowercased().contains(query)
                || $0.catalogAttr.lowercased().contains(query)
        }
    }

    private var filteredHomebrewPackages: [HomebrewPackage] {
        let query = viewModel.searchFilterText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return viewModel.homebrew.packages }
        return viewModel.homebrew.packages.filter {
            $0.name.lowercased().contains(query)
                || $0.displayName.lowercased().contains(query)
                || $0.nixpkgsAttr.lowercased().contains(query)
        }
    }

    private var filteredEvaluatedItems: [AppUpdateItem] {
        guard let result = viewModel.checkResult else { return [] }
        let query = viewModel.searchFilterText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return result.items }
        return result.items.filter { $0.pname.lowercased().contains(query) }
    }

    private var filteredFlakeInputUpdates: [FlakeInputUpdate] {
        guard let inputs = viewModel.checkResult?.flakeInputUpdates, !inputs.isEmpty else { return [] }
        let query = viewModel.searchFilterText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return inputs }
        return inputs.filter {
            $0.name.lowercased().contains(query)
                || $0.resolvedTitle.lowercased().contains(query)
                || $0.inputPath.lowercased().contains(query)
                || ($0.sourceLabel?.lowercased().contains(query) ?? false)
        }
    }

    private var hasSelfStoreUpdateItem: Bool {
        guard viewModel.hasSelfStoreUpdate else { return false }
        let q = viewModel.searchFilterText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !q.isEmpty && !"nix app store".contains(q) && !"nix-app-store".contains(q) {
            return false
        }
        if filteredManifestApps.contains(where: { isSelfAppEntry($0, bundle: nil) }) {
            return false
        }
        if filteredEvaluatedItems.contains(where: { $0.hasUpdate && $0.pname.lowercased() == "nix-app-store" }) {
            return false
        }
        return true
    }

    private var hasLockfileNotice: Bool {
        guard let result = viewModel.checkResult else { return false }
        return result.flakeLockChanged && result.flakeInputUpdates.isEmpty && !hasSearchQuery
    }

    private func rowHasUpdate(_ item: UnifiedAppRowItem) -> Bool {
        switch item {
        case .selfStoreUpdate, .lockfileNotice:
            return true
        case .manifest(let entry):
            return entryHasUpdate(entry)
        case .external(_, let pkg):
            return pkg.hasUpdate
        case .evaluated(let eval):
            return eval.hasUpdate
        case .flakeInput(let input):
            return input.changeKind != "removed"
        case .standalone, .homebrew, .externalPending:
            return false
        }
    }

    private func externalRowItems() -> [UnifiedAppRowItem] {
        let query = viewModel.searchFilterText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        var rows: [UnifiedAppRowItem] = []
        for (source, result) in filteredExternalSources {
            if let result {
                if let err = result.errorMessage, !err.isEmpty {
                    rows.append(.externalPending(source, errorMessage: err))
                } else {
                    let installed = result.packages.filter { pkg in
                        guard pkg.isInstalled else { return false }
                        if query.isEmpty || source.name.lowercased().contains(query) { return true }
                        return pkg.pname.lowercased().contains(query)
                    }
                    for pkg in installed {
                        rows.append(.external(source: source, pkg: pkg))
                    }
                }
            } else {
                rows.append(.externalPending(source, errorMessage: nil))
            }
        }
        return rows
    }

    private func flakeInputRowItems(excludingManifestInputs: Bool) -> [UnifiedAppRowItem] {
        let allInputs = filteredFlakeInputUpdates
        let directInputs = allInputs.filter(\.isDirect)
        let selected = directInputs.isEmpty ? allInputs : directInputs
        let manifestInputNames: Set<String> = excludingManifestInputs
            ? Set(viewModel.manifest.apps.compactMap { entry in
                guard entryHasUpdate(entry), let name = entry.inputName, !name.isEmpty else { return nil }
                return name
            })
            : []
        return selected
            .filter { !manifestInputNames.contains($0.name) }
            .map { .flakeInput($0) }
    }

    private var unifiedRows: [UnifiedAppRowItem] {
        var rows: [UnifiedAppRowItem] = []

        switch state.filterMode {
        case .all:
            if hasSelfStoreUpdateItem {
                rows.append(.selfStoreUpdate)
            }
            if hasLockfileNotice {
                rows.append(.lockfileNotice)
            }
            rows.append(contentsOf: filteredManifestApps.map { .manifest($0) })
            rows.append(contentsOf: filteredMigratableApps.map { .standalone($0) })
            rows.append(contentsOf: filteredHomebrewPackages.map { .homebrew($0) })
            rows.append(contentsOf: externalRowItems())

            let manifestIDs = Set(viewModel.manifest.apps.map(\.id))
            let selfShown = hasSelfStoreUpdateItem
            let nonManifestEvaluated = filteredEvaluatedItems.filter { item in
                if let mid = item.manifestEntryID, manifestIDs.contains(mid) { return false }
                if selfShown && item.pname.lowercased() == "nix-app-store" { return false }
                return true
            }
            rows.append(contentsOf: nonManifestEvaluated.map { .evaluated($0) })
            rows.append(contentsOf: flakeInputRowItems(excludingManifestInputs: true))

        case .nixFlakes:
            if hasLockfileNotice {
                rows.append(.lockfileNotice)
            }
            rows.append(contentsOf: filteredManifestApps
                .filter { $0.kind == .flake || $0.kind == .nixpkgs }
                .map { .manifest($0) })
            rows.append(contentsOf: externalRowItems())
            rows.append(contentsOf: flakeInputRowItems(excludingManifestInputs: true))

        case .nixGitHubURLs:
            rows.append(contentsOf: filteredManifestApps
                .filter { $0.kind == .githubRelease }
                .map { .manifest($0) })

        case .nativeDMGs:
            rows.append(contentsOf: filteredManifestApps
                .filter { $0.kind == .directDmg }
                .map { .manifest($0) })
            rows.append(contentsOf: filteredMigratableApps.map { .standalone($0) })

        case .homebrew:
            rows.append(contentsOf: filteredHomebrewPackages.map { .homebrew($0) })

        case .installedBinaries:
            rows.append(contentsOf: filteredEvaluatedItems.map { .evaluated($0) })
        }

        return rows.sorted { lhs, rhs in
            let lUp = rowHasUpdate(lhs)
            let rUp = rowHasUpdate(rhs)
            if lUp != rUp { return lUp }
            let cmp = lhs.sortName.localizedCaseInsensitiveCompare(rhs.sortName)
            if cmp != .orderedSame { return cmp == .orderedAscending }
            return lhs.id < rhs.id
        }
    }

    private var visibleUpdateCount: Int {
        unifiedRows.filter { rowHasUpdate($0) }.count
    }

    private var needsSingleFlakeAction: Bool {
        guard viewModel.updatesCount == 0, visibleUpdateCount == 1 else { return false }
        if hasLockfileNotice { return true }
        guard let inputs = viewModel.checkResult?.flakeInputUpdates,
              inputs.count == 1, let input = inputs.first else { return false }
        return !input.isDirect || input.changeKind == "removed"
    }

    @ViewBuilder
    private var unifiedAppsSection: some View {
        let rows = unifiedRows
        let updatableCount = rows.filter { rowHasUpdate($0) }.count

        VStack(alignment: .leading, spacing: 10) {
            filterAndActionsBar(updatableCount: updatableCount)

            if state.filterMode == .homebrew && viewModel.homebrew.installed && viewModel.homebrew.packages.isEmpty {
                homebrewAllMovedBanner
            } else if rows.isEmpty {
                emptyContentForCurrentFilter
            } else {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(rows.enumerated()), id: \.element.id) { idx, item in
                        unifiedRow(item)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(idx.isMultiple(of: 2) ? Color.clear : Color.primary.opacity(0.042))
                            )
                    }
                }
            }
        }
    }

    private func filterAndActionsBar(updatableCount: Int) -> some View {
        HStack(alignment: .center, spacing: 10) {
            Picker("Source", selection: $state.filterMode) {
                ForEach(InstalledFilterMode.allCases) { mode in
                    Text(mode.rawValue).tag(mode)
                }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .fixedSize()
            .accessibilityLabel("Filter by source")

            contextualFilterActions

            Spacer(minLength: 8)

            let isUpdatingAll = viewModel.isActive(targetKey: "update-all")
            let isQueuedAll = viewModel.isQueued(targetKey: "update-all")
            if updatableCount > 1 || needsSingleFlakeAction || isUpdatingAll || isQueuedAll {
                Button {
                    viewModel.updateAll()
                } label: {
                    if isUpdatingAll {
                        HStack(spacing: 5) {
                            ProgressView().controlSize(.mini)
                            Text("Updating All…")
                        }
                    } else if isQueuedAll {
                        Text("Queued")
                    } else {
                        Text(updatableCount > 1 ? "Update All (\(updatableCount))" : "Update")
                    }
                }
                .buttonStyle(TintedCapsuleButtonStyle(variant: .accent, compact: true))
                .disabled(isUpdatingAll || isQueuedAll)
                .padding(.trailing, 34)
            }
        }
        .padding(.horizontal, 12)
    }

    @ViewBuilder
    private var contextualFilterActions: some View {
        switch state.filterMode {
        case .nativeDMGs:
            let remaining = filteredMigratableApps.filter {
                !viewModel.isActive(targetKey: $0.id) && !viewModel.isQueued(targetKey: $0.id)
            }
            if remaining.count > 1 {
                Button("Move All to Nix (\(remaining.count))") {
                    for cand in remaining {
                        viewModel.migrateStandaloneToNix(cand)
                    }
                }
                .buttonStyle(TintedCapsuleButtonStyle(variant: .accent, compact: true))
            }

        case .homebrew:
            if viewModel.homebrew.installed && !viewModel.homebrew.packages.isEmpty {
                let migratableRemaining = filteredHomebrewPackages.filter {
                    $0.canMoveToNix && !viewModel.isActive(targetKey: $0.id) && !viewModel.isQueued(targetKey: $0.id)
                }
                if migratableRemaining.count > 1 {
                    Button("Move All to Nix (\(migratableRemaining.count))") {
                        for pkg in migratableRemaining {
                            viewModel.migrateHomebrewPackageToNix(pkg)
                        }
                    }
                    .buttonStyle(TintedCapsuleButtonStyle(variant: .accent, compact: true))
                }
                if !viewModel.homebrew.managedByNix {
                    let isAdopting = viewModel.isActive(targetKey: "adopt-homebrew")
                    Button {
                        viewModel.showAdoptHomebrewConfirmation = true
                    } label: {
                        if isAdopting {
                            HStack(spacing: 5) {
                                ProgressView().controlSize(.mini)
                                Text("Moving…")
                            }
                        } else {
                            Text("Move Homebrew to Nix")
                        }
                    }
                    .buttonStyle(TintedCapsuleButtonStyle(variant: .neutral, compact: true))
                    .disabled(isAdopting || viewModel.isQueued(targetKey: "adopt-homebrew"))
                    .help("Adopt Homebrew taps, formulae, and casks declaratively in flake.nix via nix-darwin")
                } else {
                    sourceBadge("Managed by Nix", tint: .green)
                }
                if viewModel.isScanningHomebrew {
                    ProgressView().controlSize(.mini)
                }
            }

        default:
            EmptyView()
        }
    }

    @ViewBuilder
    private var emptyContentForCurrentFilter: some View {
        switch state.filterMode {
        case .all:
            emptyFilterState(
                symbol: "shippingbox",
                title: hasSearchQuery ? "No matching apps or packages" : "No apps installed yet",
                subtitle: "Search nixpkgs above, paste a GitHub repo or flake URL, or drop a .dmg file anywhere in this window."
            )
        case .nixFlakes:
            emptyFilterState(
                symbol: "link.circle",
                title: hasSearchQuery ? "No matching Nix flake apps" : "No Nix flake apps installed",
                subtitle: "Search nixpkgs or paste a flake reference in the search bar to install declaratively."
            )
        case .nixGitHubURLs:
            emptyFilterState(
                symbol: "arrow.down.circle",
                title: hasSearchQuery ? "No matching GitHub Release apps" : "No GitHub Release apps installed",
                subtitle: "Paste a GitHub repository URL into the search bar to install a release."
            )
        case .nativeDMGs:
            emptyFilterState(
                symbol: "externaldrive",
                title: hasSearchQuery ? "No matching native DMG apps" : "No native DMG apps found",
                subtitle: "Drop a .dmg file anywhere in this window to install it declaratively."
            )
        case .homebrew:
            if !viewModel.homebrew.installed {
                emptyFilterState(
                    symbol: "mug",
                    title: "Homebrew is not installed",
                    subtitle: "No Homebrew installation was detected on this Mac."
                )
            } else {
                emptyFilterState(
                    symbol: "magnifyingglass",
                    title: "No matching Homebrew packages",
                    subtitle: "Try a different search query."
                )
            }
        case .installedBinaries:
            if viewModel.checkResult == nil {
                VStack(spacing: 12) {
                    Text("No flake package scan cached yet.")
                        .font(.headline)
                    Text("Run Check Updates to evaluate all packages in \(viewModel.config.flakePath)#\(viewModel.config.hostName).")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                    Button("Scan Flake Packages") {
                        viewModel.checkForUpdates()
                    }
                    .buttonStyle(TintedCapsuleButtonStyle(variant: .accent))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 56)
            } else {
                emptyFilterState(
                    symbol: "terminal",
                    title: hasSearchQuery ? "No matching packages" : "No flake packages found",
                    subtitle: "Try a different search query."
                )
            }
        }
    }

    private var homebrewAllMovedBanner: some View {
        HStack(spacing: 14) {
            Image(systemName: "checkmark.seal.fill")
                .font(.title2)
                .foregroundColor(.green)
            VStack(alignment: .leading, spacing: 2) {
                Text("All Homebrew packages have been moved to Nix")
                    .font(.headline)
                Text("Homebrew at \(viewModel.homebrew.prefix.isEmpty ? "/opt/homebrew" : viewModel.homebrew.prefix) has no remaining formulae or casks installed.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            Spacer()
            let isRemovingBrew = viewModel.isActive(targetKey: "uninstall-homebrew")
            Button {
                viewModel.showUninstallHomebrewConfirmation = true
            } label: {
                if isRemovingBrew {
                    HStack(spacing: 5) {
                        ProgressView().controlSize(.mini)
                        Text("Deleting…")
                    }
                } else {
                    Text("Delete Homebrew")
                }
            }
            .buttonStyle(TintedCapsuleButtonStyle(variant: .destructive))
            .disabled(isRemovingBrew || viewModel.isQueued(targetKey: "uninstall-homebrew"))
        }
        .padding(14)
        .translucentSurface(cornerRadius: 14, tint: .green)
    }

    private func emptyFilterState(symbol: String, title: String, subtitle: String) -> some View {
        VStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 38))
                .foregroundColor(.secondary)
            Text(title)
                .font(.headline)
            Text(subtitle)
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 440)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 56)
    }

    // MARK: - Duplicates Banner

    private var duplicatesBanner: some View {
        HStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.title3)
                .foregroundColor(.orange)
            VStack(alignment: .leading, spacing: 2) {
                Text(
                    viewModel.duplicates.count == 1
                        ? "1 duplicate standalone app found outside Nix App Store"
                        : "\(viewModel.duplicates.count) duplicate standalone apps found outside Nix App Store"
                )
                .font(.headline)
                Text("Nix App Store prioritizes its managed copies. Move duplicate copies in /Applications or ~/Applications to Trash, or quit Nix for an individual app from its menu.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            Spacer()
            Button("Trash Duplicate\(viewModel.duplicates.count == 1 ? "" : "s")") {
                viewModel.trashAllDuplicates()
            }
            .buttonStyle(TintedCapsuleButtonStyle(variant: .destructive, compact: true))
            .disabled(viewModel.isActive(targetKey: "trash-all-duplicates") || viewModel.isQueued(targetKey: "trash-all-duplicates"))
        }
        .padding(14)
        .translucentSurface(cornerRadius: 14, tint: .orange)
    }

    // MARK: - Congruent Row Template

    @ViewBuilder
    private func unifiedRow(_ item: UnifiedAppRowItem) -> some View {
        switch item {
        case .selfStoreUpdate:
            selfStoreUpdateRow
        case .lockfileNotice:
            lockfileNoticeRow
        case .manifest(let entry):
            manifestRow(entry)
        case .standalone(let cand):
            standaloneRow(cand)
        case .homebrew(let pkg):
            homebrewRow(pkg)
        case .external(let source, let pkg):
            externalRow(pkg, source: source)
        case .externalPending(let source, let errorMessage):
            externalPendingRow(source, errorMessage: errorMessage)
        case .evaluated(let eval):
            evaluatedRow(eval)
        case .flakeInput(let input):
            flakeInputRow(input)
        }
    }

    private func congruentRow<Icon: View, Badges: View, Subtitle: View, Action: View, Trailing: View>(
        @ViewBuilder icon: () -> Icon,
        title: () -> String,
        @ViewBuilder badges: () -> Badges,
        @ViewBuilder subtitle: () -> Subtitle,
        @ViewBuilder action: () -> Action,
        @ViewBuilder trailing: () -> Trailing
    ) -> some View {
        HStack(alignment: .center, spacing: 12) {
            icon()
                .frame(width: 36, height: 36)

            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .center, spacing: 6) {
                    Text(title())
                        .font(.system(size: 13.5, weight: .semibold))
                        .lineLimit(1)
                    badges()
                }
                subtitle()
            }

            Spacer(minLength: 10)

            HStack(spacing: 6) {
                action()
                trailing()
                    .frame(width: 28, height: 28)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private func symbolIcon(_ name: String, tint: Color) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(tint.opacity(0.13))
            Image(systemName: name)
                .font(.system(size: 15, weight: .medium))
                .foregroundColor(tint)
        }
    }

    private func bundleIcon(_ path: String) -> some View {
        Image(nsImage: AppIconStore.shared.bundleIcon(forPath: path))
            .resizable()
            .interpolation(.high)
            .aspectRatio(contentMode: .fit)
    }

    private func sourceBadge(_ text: String, tint: Color = .secondary) -> some View {
        Text(text)
            .font(.caption2.weight(.medium))
            .padding(.horizontal, 6)
            .padding(.vertical, 1.5)
            .background(Capsule().fill(tint.opacity(tint == .secondary ? 0.13 : 0.16)))
            .foregroundColor(tint)
            .lineLimit(1)
    }

    private func rowOverflowMenu<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        Menu {
            content()
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(.secondary)
                .frame(width: 28, height: 28)
                .contentShape(Circle())
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
    }

    private func manifestBadge(for kind: StoreAppKind) -> (label: String, tint: Color) {
        switch kind {
        case .nixpkgs: return ("nixpkgs", .secondary)
        case .flake: return ("Flake", .purple)
        case .githubRelease: return ("GitHub", .accentColor)
        case .directDmg: return ("DMG", .secondary)
        }
    }

    private var selfStoreUpdateRow: some View {
        congruentRow {
            if !viewModel.selfBundlePath.isEmpty {
                bundleIcon(viewModel.selfBundlePath)
            } else {
                symbolIcon("shippingbox.fill", tint: .accentColor)
            }
        } title: {
            "Nix App Store"
        } badges: {
            sourceBadge("This app", tint: .accentColor)
        } subtitle: {
            if let transition = selfStoreUpdateVersionTransition {
                VersionTransitionLabel(oldVersion: transition.old, newVersion: transition.new)
            } else {
                Text(viewModel.storeUpdate.message)
                    .font(.caption.weight(.medium))
                    .foregroundColor(.accentColor)
                    .lineLimit(1)
            }
        } action: {
            if let action = viewModel.storeUpdate.action {
                switch action {
                case .updateInput:
                    Button("Update via Nix") {
                        viewModel.applyStoreUpdate()
                    }
                    .buttonStyle(TintedCapsuleButtonStyle(variant: .accent, compact: true))
                case .restart:
                    Button("Update & Restart") {
                        viewModel.applyStoreUpdate()
                    }
                    .buttonStyle(TintedCapsuleButtonStyle(variant: .accent, compact: true))
                }
            }
        } trailing: {
            Color.clear
        }
    }

    private var lockfileNoticeRow: some View {
        congruentRow {
            symbolIcon("arrow.triangle.branch", tint: .accentColor)
        } title: {
            "System flake lock changed"
        } badges: {
            sourceBadge("Flake", tint: .purple)
        } subtitle: {
            Text("Run Check Updates to inspect the exact flake inputs and commit revisions.")
                .font(.caption)
                .foregroundColor(.secondary)
                .lineLimit(1)
        } action: {
            Button("Check Updates") {
                viewModel.checkForUpdates()
            }
            .buttonStyle(TintedCapsuleButtonStyle(variant: .accent, compact: true))
            .disabled(viewModel.isActive(targetKey: "check-updates") || viewModel.isQueued(targetKey: "check-updates"))
        } trailing: {
            Color.clear
        }
    }

    private func manifestRow(_ entry: StoreAppEntry) -> some View {
        let lookupAttr = entry.kind == .nixpkgs ? (entry.attr ?? entry.name) : entry.effectivePackageKey
        let matched = viewModel.checkResult?.items.first { $0.manifestEntryID == entry.id }
        let matchedBundle: String? = {
            guard let path = matched?.appBundlePath, !path.isEmpty,
                  FileManager.default.fileExists(atPath: path) else { return nil }
            return path
        }()
        let bundle = matchedBundle ?? viewModel.bundlePath(forAttr: lookupAttr, name: entry.name, flakeUrl: entry.flakeUrl)
        let isSelf = isSelfAppEntry(entry, bundle: bundle)
        let isThirdParty = entry.kind == .flake || entry.kind == .githubRelease || entry.kind == .directDmg
        let primaryDuplicate = viewModel.duplicates.first { $0.manifestEntryID == entry.id }
        let isBusyThis = viewModel.isActive(targetKey: entry.id)
            || (entry.kind == .flake && entry.inputName?.isEmpty == false && viewModel.isActive(targetKey: entry.inputName!))
        let isQueuedThis = viewModel.isQueued(targetKey: entry.id)
            || (entry.kind == .flake && entry.inputName?.isEmpty == false && viewModel.isQueued(targetKey: entry.inputName!))
        let hasUpdate = entryHasUpdate(entry)
        let version = installedVersion(for: entry, matched: matched, bundle: bundle)
        let updateTransition = updateVersionTransition(for: entry, matched: matched, bundle: bundle, isSelf: isSelf)
        let repoURL = githubURL(for: entry)
        let badge = manifestBadge(for: entry.kind)

        return congruentRow {
            if let bundle {
                bundleIcon(bundle)
            } else {
                symbolIcon(symbolForEntryKind(entry.kind), tint: isThirdParty ? .purple : .accentColor)
            }
        } title: {
            entry.name
        } badges: {
            sourceBadge(isSelf ? "This app" : badge.label, tint: isSelf ? .accentColor : badge.tint)
            if let dup = primaryDuplicate {
                sourceBadge("Duplicate in \(dup.locationLabel)", tint: .orange)
            }
        } subtitle: {
            if let transition = updateTransition {
                VersionTransitionLabel(oldVersion: transition.old, newVersion: transition.new)
            } else if let desc = entry.description, !desc.isEmpty {
                Text(desc)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            } else if let version {
                Text("\(cleanSourceLabel(for: entry)) · v\(version)")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            } else {
                Text(cleanSourceLabel(for: entry))
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
        } action: {
            if hasUpdate || isBusyThis || isQueuedThis {
                queueAwareUpdateButton(
                    label: "Update",
                    targetKey: entry.id,
                    isUpdating: isBusyThis,
                    isQueued: isQueuedThis
                ) {
                    triggerEntryUpdate(entry, isSelf: isSelf)
                }
            } else if isSelf {
                let isCheckingSelf = viewModel.storeUpdate.channel == "nix"
                    ? (viewModel.isActive(targetKey: "check-updates") || viewModel.isQueued(targetKey: "check-updates"))
                    : viewModel.storeUpdate.checking
                Button {
                    if viewModel.storeUpdate.channel == "nix" {
                        viewModel.checkForUpdates()
                    } else {
                        viewModel.checkStoreUpdate()
                    }
                } label: {
                    if isCheckingSelf {
                        HStack(spacing: 5) {
                            ProgressView().controlSize(.mini)
                            Text("Checking…")
                        }
                    } else {
                        Text("Check")
                    }
                }
                .buttonStyle(TintedCapsuleButtonStyle(variant: .neutral, compact: true))
                .disabled(isCheckingSelf)
            } else if let bundle {
                Button("Open") {
                    viewModel.openApp(at: bundle)
                }
                .buttonStyle(TintedCapsuleButtonStyle(variant: .accent, compact: true))
            }
        } trailing: {
            rowOverflowMenu {
                if let dup = primaryDuplicate {
                    Button {
                        viewModel.trashDuplicate(dup)
                    } label: {
                        Label("Trash \(dup.locationLabel) Duplicate", systemImage: "trash")
                    }
                    Button {
                        viewModel.pendingKeepStandalone = dup
                    } label: {
                        Label("Keep \(dup.locationLabel) Copy (Quit Nix)", systemImage: "arrow.uturn.backward")
                    }
                    Divider()
                }
                if let repoURL {
                    Button {
                        NSWorkspace.shared.open(repoURL)
                    } label: {
                        Label("View on GitHub", systemImage: "safari")
                    }
                }
                if let bundle {
                    Button {
                        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: bundle)])
                    } label: {
                        Label("Reveal in Finder", systemImage: "folder")
                    }
                    if !isSelf {
                        Button {
                            viewModel.pendingMoveToApplications = MoveToApplicationsRequest(
                                entry: entry,
                                bundlePath: bundle
                            )
                        } label: {
                            Label("Move to /Applications (Quit Nix)", systemImage: "arrow.up.right.square")
                        }
                    }
                }
                Divider()
                Button(role: .destructive) {
                    viewModel.pendingRemovalEntry = entry
                } label: {
                    Label("Remove \(entry.name)", systemImage: "trash")
                }
            }
        }
        .help(cleanSourceLabel(for: entry))
    }

    private func standaloneRow(_ candidate: StandaloneAppCandidate) -> some View {
        let isMoving = viewModel.isActive(targetKey: candidate.id)
        let isQueued = viewModel.isQueued(targetKey: candidate.id)

        return congruentRow {
            bundleIcon(candidate.bundlePath)
        } title: {
            candidate.appName
        } badges: {
            sourceBadge("Standalone", tint: .secondary)
            sourceBadge(candidate.locationLabel, tint: .secondary)
        } subtitle: {
            Text(candidate.summary.isEmpty ? "→ nixpkgs#\(candidate.catalogAttr)" : candidate.summary)
                .font(.caption)
                .foregroundColor(.secondary)
                .lineLimit(1)
        } action: {
            if isMoving {
                Button {} label: {
                    HStack(spacing: 5) {
                        ProgressView().controlSize(.mini)
                        Text("Moving…")
                    }
                }
                .buttonStyle(TintedCapsuleButtonStyle(variant: .accent, compact: true))
                .disabled(true)
            } else if isQueued {
                Button {
                    viewModel.cancelQueuedOperation(targetKey: candidate.id)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "clock")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text("Queued")
                    }
                }
                .buttonStyle(TintedCapsuleButtonStyle(variant: .queued, compact: true))
                .help("Queued for next Nix switch; click to cancel")
            } else {
                Button("Move to Nix") {
                    viewModel.migrateStandaloneToNix(candidate)
                }
                .buttonStyle(TintedCapsuleButtonStyle(variant: .accent, compact: true))
                .help("Install nixpkgs#\(candidate.catalogAttr) and move \(candidate.bundlePath) to Trash")
            }
        } trailing: {
            rowOverflowMenu {
                Button {
                    NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: candidate.bundlePath)])
                } label: {
                    Label("Reveal in Finder", systemImage: "folder")
                }
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(candidate.bundlePath, forType: .string)
                } label: {
                    Label("Copy App Path", systemImage: "doc.on.doc")
                }
            }
        }
    }

    private func homebrewRow(_ pkg: HomebrewPackage) -> some View {
        let isMoving = viewModel.isActive(targetKey: pkg.id)
        let isQueued = viewModel.isQueued(targetKey: pkg.id)

        return congruentRow {
            symbolIcon(pkg.isCask ? "shippingbox.fill" : "terminal", tint: .orange)
        } title: {
            pkg.name
        } badges: {
            sourceBadge("Homebrew", tint: .orange)
            if pkg.isCask {
                sourceBadge("cask", tint: .secondary)
            }
        } subtitle: {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                if !pkg.version.isEmpty {
                    Text(pkg.version)
                        .font(.system(.caption, design: .monospaced))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                if !pkg.nixpkgsAttr.isEmpty {
                    Text("→ nixpkgs#\(pkg.nixpkgsAttr)")
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundColor(.accentColor.opacity(0.85))
                        .lineLimit(1)
                }
                if !pkg.summary.isEmpty {
                    Text(pkg.summary)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
            }
        } action: {
            if isMoving {
                Button {} label: {
                    HStack(spacing: 5) {
                        ProgressView().controlSize(.mini)
                        Text(pkg.alreadyInNix ? "Removing…" : "Moving…")
                    }
                }
                .buttonStyle(TintedCapsuleButtonStyle(variant: .accent, compact: true))
                .disabled(true)
            } else if isQueued {
                Button {
                    viewModel.cancelQueuedOperation(targetKey: pkg.id)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "clock")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text("Queued")
                    }
                }
                .buttonStyle(TintedCapsuleButtonStyle(variant: .queued, compact: true))
                .help("Click to cancel from queue")
            } else if pkg.alreadyInNix {
                Button("Remove from Brew") {
                    viewModel.removeDuplicateHomebrewPackage(pkg)
                }
                .buttonStyle(TintedCapsuleButtonStyle(variant: .neutral, compact: true))
                .help("Already installed in Nix; uninstall the Homebrew copy")
            } else if pkg.canMoveToNix {
                Button("Move to Nix") {
                    viewModel.migrateHomebrewPackageToNix(pkg)
                }
                .buttonStyle(TintedCapsuleButtonStyle(variant: .accent, compact: true))
                .help("Install nixpkgs#\(pkg.nixpkgsAttr) and uninstall \(pkg.name) from Homebrew")
            } else {
                Text("Brew only")
                    .font(.caption.weight(.medium))
                    .foregroundColor(.secondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Color.primary.opacity(0.05)))
            }
        } trailing: {
            rowOverflowMenu {
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(pkg.name, forType: .string)
                } label: {
                    Label("Copy Package Name", systemImage: "doc.on.doc")
                }
            }
        }
    }

    private func externalRow(_ pkg: ExternalSourcePackage, source: ExternalPackageSource) -> some View {
        let tool = ToolRemoval(source: source, name: pkg.pname)
        let canRemove = tool.supported
        let isUpdating = viewModel.isActive(targetKey: source.id)
        let isQueued = viewModel.isQueued(targetKey: source.id)

        return congruentRow {
            symbolIcon("terminal", tint: .secondary)
        } title: {
            pkg.pname
        } badges: {
            sourceBadge(source.name, tint: .secondary)
        } subtitle: {
            if pkg.hasUpdate {
                VersionTransitionLabel(oldVersion: pkg.currentVersion, newVersion: pkg.availableVersion)
            } else if !pkg.currentVersion.isEmpty {
                Text(pkg.currentVersion)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
        } action: {
            if pkg.hasUpdate || isUpdating || isQueued {
                queueAwareUpdateButton(
                    label: "Update",
                    targetKey: source.id,
                    isUpdating: isUpdating,
                    isQueued: isQueued
                ) {
                    viewModel.updateExternalSource(source)
                }
            }
        } trailing: {
            rowOverflowMenu {
                Button {
                    pendingToolRemoval = tool
                } label: {
                    Label("Remove \(pkg.pname)…", systemImage: "trash")
                }
                .disabled(!canRemove || isUpdating || isQueued)
                Divider()
                Button {
                    openExternalSourceFile(source)
                } label: {
                    Label("Edit \(sourceFileName(source))", systemImage: "doc.text")
                }
                Button {
                    revealExternalSourceFile(source)
                } label: {
                    Label("Reveal Nix File in Finder", systemImage: "folder")
                }
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(pkg.pname, forType: .string)
                } label: {
                    Label("Copy Package Name", systemImage: "doc.on.doc")
                }
                Divider()
                Button(role: .destructive) {
                    viewModel.pendingExternalSourceRemoval = source
                } label: {
                    Label("Stop Tracking \(source.name)", systemImage: "xmark.circle")
                }
            }
        }
    }

    private func externalPendingRow(_ source: ExternalPackageSource, errorMessage: String?) -> some View {
        congruentRow {
            symbolIcon(
                errorMessage != nil ? "exclamationmark.triangle.fill" : "shippingbox",
                tint: errorMessage != nil ? .red : .secondary
            )
        } title: {
            source.name
        } badges: {
            sourceBadge("External", tint: .secondary)
        } subtitle: {
            if let err = errorMessage, !err.isEmpty {
                Text(err)
                    .font(.caption)
                    .foregroundColor(.red)
                    .lineLimit(1)
            } else {
                Text("Click Check Updates to scan this external source.")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
        } action: {
            Button("Check Updates") {
                viewModel.checkForUpdates()
            }
            .buttonStyle(TintedCapsuleButtonStyle(variant: .neutral, compact: true))
            .disabled(viewModel.isActive(targetKey: "check-updates") || viewModel.isQueued(targetKey: "check-updates"))
        } trailing: {
            rowOverflowMenu {
                Button {
                    openExternalSourceFile(source)
                } label: {
                    Label("Edit \(sourceFileName(source))", systemImage: "doc.text")
                }
                Button {
                    revealExternalSourceFile(source)
                } label: {
                    Label("Reveal Nix File in Finder", systemImage: "folder")
                }
                Divider()
                Button(role: .destructive) {
                    viewModel.pendingExternalSourceRemoval = source
                } label: {
                    Label("Stop Tracking \(source.name)", systemImage: "xmark.circle")
                }
            }
        }
    }

    private func evaluatedRow(_ item: AppUpdateItem) -> some View {
        let resolvedBundlePath: String? = {
            if let bpath = item.appBundlePath, !bpath.isEmpty,
               FileManager.default.fileExists(atPath: bpath) {
                return bpath
            }
            return viewModel.bundlePath(forAttr: item.pname, name: item.pname)
        }()
        let matchedEntry: StoreAppEntry? = {
            guard let entryID = item.manifestEntryID else { return nil }
            return viewModel.manifest.apps.first(where: { $0.id == entryID })
        }()
        let isSelf: Bool = {
            if let entry = matchedEntry { return isSelfAppEntry(entry, bundle: resolvedBundlePath) }
            return item.pname.lowercased() == "nix-app-store"
        }()
        let badgeLabel: String = {
            switch item.source.lowercased() {
            case "system": return "System"
            case "home": return "Home"
            case "github": return "GitHub"
            default: return "Flake"
            }
        }()

        return congruentRow {
            if let bpath = resolvedBundlePath {
                bundleIcon(bpath)
            } else {
                symbolIcon(item.isGUIApp ? "app.fill" : "terminal", tint: .secondary)
            }
        } title: {
            item.pname
        } badges: {
            sourceBadge(badgeLabel, tint: .secondary)
        } subtitle: {
            if item.hasUpdate {
                VersionTransitionLabel(oldVersion: item.currentVersion, newVersion: item.availableVersion)
            } else {
                Text(item.currentVersion.isEmpty ? "installed" : "v\(item.currentVersion)")
                    .font(.system(.caption, design: .monospaced))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
        } action: {
            if item.hasUpdate {
                if let entry = matchedEntry {
                    queueAwareUpdateButton(
                        label: "Update",
                        targetKey: entry.id,
                        isUpdating: viewModel.isActive(targetKey: entry.id),
                        isQueued: viewModel.isQueued(targetKey: entry.id)
                    ) {
                        triggerEntryUpdate(entry, isSelf: isSelf)
                    }
                } else {
                    let targetKey = item.flakeInputName ?? item.id
                    queueAwareUpdateButton(
                        label: (item.flakeInputName != nil && item.flakeInputName != "nixpkgs") ? "Update" : "Update nixpkgs",
                        targetKey: targetKey,
                        isUpdating: viewModel.isActive(targetKey: targetKey),
                        isQueued: viewModel.isQueued(targetKey: targetKey)
                    ) {
                        if let inputName = item.flakeInputName, !inputName.isEmpty, inputName != "nixpkgs" {
                            viewModel.updateSingleInput(inputName, displayName: item.pname, targetID: targetKey)
                        } else {
                            viewModel.updateSingleInput("nixpkgs", displayName: "nixpkgs apps", targetID: targetKey)
                        }
                    }
                }
            } else if !isSelf, let bpath = resolvedBundlePath {
                Button("Open") {
                    viewModel.openApp(at: bpath)
                }
                .buttonStyle(TintedCapsuleButtonStyle(variant: .accent, compact: true))
            }
        } trailing: {
            rowOverflowMenu {
                if let bpath = resolvedBundlePath {
                    Button {
                        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: bpath)])
                    } label: {
                        Label("Reveal in Finder", systemImage: "folder")
                    }
                }
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(item.pname, forType: .string)
                } label: {
                    Label("Copy Package Name", systemImage: "doc.on.doc")
                }
                if let entry = matchedEntry {
                    if let repoURL = githubURL(for: entry) {
                        Button {
                            NSWorkspace.shared.open(repoURL)
                        } label: {
                            Label("View on GitHub", systemImage: "safari")
                        }
                    }
                    Divider()
                    Button(role: .destructive) {
                        viewModel.pendingRemovalEntry = entry
                    } label: {
                        Label("Remove \(entry.name)", systemImage: "trash")
                    }
                } else {
                    Divider()
                    Button {
                        let flakeFile = URL(fileURLWithPath: NSString(string: viewModel.config.flakePath).expandingTildeInPath)
                            .appendingPathComponent("flake.nix")
                        NSWorkspace.shared.open(flakeFile)
                    } label: {
                        Label("Open flake.nix", systemImage: "doc.text")
                    }
                }
            }
        }
    }

    private func flakeInputBundlePath(_ input: FlakeInputUpdate) -> String? {
        guard input.isDirect else { return nil }
        if let entry = viewModel.manifest.apps.first(where: { $0.inputName == input.name }) {
            let lookupAttr = entry.kind == .nixpkgs ? (entry.attr ?? entry.name) : entry.effectivePackageKey
            return viewModel.bundlePath(forAttr: lookupAttr, name: entry.name, flakeUrl: entry.flakeUrl)
        }
        if input.resolvedTitle == "Nix App Store", !viewModel.selfBundlePath.isEmpty {
            return viewModel.selfBundlePath
        }
        return nil
    }

    private func flakeInputRow(_ input: FlakeInputUpdate) -> some View {
        let bundlePath = flakeInputBundlePath(input)
        let isAdded = input.changeKind == "added"
        let isRemoved = input.changeKind == "removed"
        let tintColor: Color = isRemoved ? .red : (isAdded ? .green : (input.isDirect ? .accentColor : .secondary))

        return congruentRow {
            if let bpath = bundlePath {
                bundleIcon(bpath)
            } else {
                symbolIcon(
                    input.isDirect ? "arrow.triangle.branch" : "point.3.connected.trianglepath.dotted",
                    tint: tintColor
                )
            }
        } title: {
            input.resolvedTitle
        } badges: {
            sourceBadge("Flake Input", tint: .purple)
            if isAdded || isRemoved {
                sourceBadge(isAdded ? "Added" : "Removed", tint: isAdded ? .green : .red)
            }
        } subtitle: {
            HStack(spacing: 6) {
                if isAdded, !input.shortNewVersion.isEmpty {
                    VersionTransitionLabel(
                        oldVersion: "",
                        newVersion: input.shortNewVersion,
                        newURL: input.newCommitURL
                    )
                } else if isRemoved, !input.shortOldVersion.isEmpty {
                    if let oldURL = input.oldCommitURL {
                        CommitHashLink(label: input.shortOldVersion, url: oldURL, color: .secondary, weight: .regular)
                    } else {
                        Text(input.shortOldVersion)
                            .font(.system(.caption, design: .monospaced))
                            .foregroundColor(.secondary)
                    }
                } else if !input.shortNewVersion.isEmpty {
                    VersionTransitionLabel(
                        oldVersion: input.shortOldVersion,
                        newVersion: input.shortNewVersion,
                        oldURL: input.oldCommitURL,
                        newURL: input.newCommitURL
                    )
                }

                if let dateStr = input.formattedDateTransition {
                    Text(dateStr)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                } else if let source = input.sourceLabel, !source.isEmpty {
                    Text(source)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
        } action: {
            if input.isDirect && !isRemoved {
                let targetKey = input.name
                queueAwareUpdateButton(
                    label: "Update",
                    targetKey: targetKey,
                    isUpdating: viewModel.isActive(targetKey: targetKey),
                    isQueued: viewModel.isQueued(targetKey: targetKey)
                ) {
                    viewModel.updateSingleInput(
                        input.name,
                        displayName: input.resolvedTitle,
                        targetID: targetKey
                    )
                }
            }
        } trailing: {
            rowOverflowMenu {
                if let urlStr = input.compareUrl, !urlStr.isEmpty, let url = URL(string: urlStr) {
                    Button {
                        NSWorkspace.shared.open(url)
                    } label: {
                        Label("View Diff in Browser", systemImage: "arrow.up.right")
                    }
                }
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(input.name, forType: .string)
                } label: {
                    Label("Copy Input Name", systemImage: "doc.on.doc")
                }
            }
        }
    }

    // MARK: - Helpers

    @ViewBuilder
    private func queueAwareUpdateButton(
        label: String,
        targetKey: String,
        isUpdating: Bool,
        isQueued: Bool,
        action: @escaping () -> Void
    ) -> some View {
        let isUpdatingAll = viewModel.isActive(targetKey: "update-all")
        let isQueuedAll = viewModel.isQueued(targetKey: "update-all")
        if isUpdating || isUpdatingAll {
            Button {} label: {
                HStack(spacing: 5) {
                    ProgressView().controlSize(.mini)
                    Text("Updating…")
                }
            }
            .buttonStyle(TintedCapsuleButtonStyle(variant: .accent, compact: true))
            .disabled(true)
        } else if isQueued {
            Button {
                viewModel.cancelQueuedOperation(targetKey: targetKey)
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "clock")
                        .font(.system(size: 10.5, weight: .semibold))
                    Text("Queued")
                }
            }
            .buttonStyle(TintedCapsuleButtonStyle(variant: .queued, compact: true))
            .help("Click to cancel from queue")
        } else if isQueuedAll {
            Button {} label: {
                HStack(spacing: 4) {
                    Image(systemName: "clock")
                        .font(.system(size: 10.5, weight: .semibold))
                    Text("Queued")
                }
            }
            .buttonStyle(TintedCapsuleButtonStyle(variant: .queued, compact: true))
            .disabled(true)
        } else {
            Button(label, action: action)
                .buttonStyle(TintedCapsuleButtonStyle(variant: .accent, compact: true))
        }
    }

    private var selfStoreUpdateVersionTransition: (old: String, new: String)? {
        if case .restart(let available) = viewModel.storeUpdate.action, !available.isEmpty {
            let old = !viewModel.storeUpdate.current.isEmpty ? viewModel.storeUpdate.current : viewModel.appVersion
            return (old, available)
        }
        if let selfMatch = viewModel.checkResult?.items.first(where: {
            $0.pname.lowercased() == "nix-app-store" && $0.hasUpdate && !$0.availableVersion.isEmpty
        }) {
            let old = !selfMatch.currentVersion.isEmpty ? selfMatch.currentVersion : viewModel.storeUpdate.current
            return (old, selfMatch.availableVersion)
        }
        return nil
    }

    private func updateVersionTransition(
        for entry: StoreAppEntry,
        matched: AppUpdateItem?,
        bundle: String?,
        isSelf: Bool
    ) -> (old: String, new: String)? {
        if let matched, matched.hasUpdate, !matched.availableVersion.isEmpty {
            let old = !matched.currentVersion.isEmpty
                ? matched.currentVersion
                : (installedVersion(for: entry, matched: matched, bundle: bundle) ?? "")
            return (old, matched.availableVersion)
        }
        if isSelf {
            if case .restart(let available) = viewModel.storeUpdate.action, !available.isEmpty {
                let old = !viewModel.storeUpdate.current.isEmpty
                    ? viewModel.storeUpdate.current
                    : (installedVersion(for: entry, matched: matched, bundle: bundle) ?? viewModel.appVersion)
                return (old, available)
            }
            if let selfMatch = viewModel.checkResult?.items.first(where: {
                $0.pname.lowercased() == "nix-app-store" && $0.hasUpdate && !$0.availableVersion.isEmpty
            }) {
                let old = !selfMatch.currentVersion.isEmpty
                    ? selfMatch.currentVersion
                    : (installedVersion(for: entry, matched: selfMatch, bundle: bundle) ?? viewModel.appVersion)
                return (old, selfMatch.availableVersion)
            }
        }
        return nil
    }

    private func entryHasUpdate(_ entry: StoreAppEntry) -> Bool {
        let matched = viewModel.checkResult?.items.first { $0.manifestEntryID == entry.id }
        if matched?.hasUpdate == true { return true }
        if isSelfAppEntry(entry, bundle: nil) && viewModel.hasSelfStoreUpdate { return true }
        return false
    }

    private func isSelfAppEntry(_ entry: StoreAppEntry, bundle: String?) -> Bool {
        if let flake = entry.flakeUrl?.lowercased(), flake.contains("osbyrne/nix-app-store") {
            return true
        }
        if let repo = entry.githubRepo?.lowercased(), repo == "osbyrne/nix-app-store" {
            return true
        }
        if let bundle, !viewModel.selfBundlePath.isEmpty {
            let lhs = URL(fileURLWithPath: bundle).resolvingSymlinksInPath().path
            let rhs = URL(fileURLWithPath: viewModel.selfBundlePath).resolvingSymlinksInPath().path
            if lhs == rhs { return true }
        }
        return entry.name.lowercased() == "nix app store"
    }

    private func symbolForEntryKind(_ kind: StoreAppKind) -> String {
        switch kind {
        case .githubRelease: return "arrow.down.circle.fill"
        case .flake: return "link.circle.fill"
        case .directDmg: return "externaldrive.fill"
        case .nixpkgs: return "terminal.fill"
        }
    }

    private func installedVersion(for entry: StoreAppEntry, matched: AppUpdateItem?, bundle: String?) -> String? {
        if let ver = matched?.currentVersion, !ver.isEmpty {
            return ver
        }
        if (entry.kind == .githubRelease || entry.kind == .directDmg), let ver = entry.releaseVersion, !ver.isEmpty {
            return ver
        }
        if let bundle,
           let info = Bundle(path: bundle)?.infoDictionary,
           let short = info["CFBundleShortVersionString"] as? String,
           !short.isEmpty {
            return short
        }
        return nil
    }

    private func githubURL(for entry: StoreAppEntry) -> URL? {
        if let repo = entry.githubRepo, !repo.isEmpty {
            return URL(string: "https://github.com/\(repo)")
        }
        if let flake = entry.flakeUrl, flake.hasPrefix("github:") {
            let trimmed = String(flake.dropFirst("github:".count))
            let parts = trimmed.split(separator: "/")
            if parts.count >= 2 {
                return URL(string: "https://github.com/\(parts[0])/\(parts[1])")
            }
        }
        return nil
    }

    private func cleanSourceLabel(for entry: StoreAppEntry) -> String {
        switch entry.kind {
        case .flake:
            let base = entry.flakeUrl ?? "flake"
            if let out = entry.outputAttr, !out.isEmpty, out != "default" {
                return "\(base)#\(out)"
            }
            return base
        case .nixpkgs:
            return "nixpkgs#\(entry.attr ?? entry.name)"
        case .githubRelease:
            return "github:\(entry.githubRepo ?? entry.name)"
        case .directDmg:
            return "dmg:\(entry.assetName ?? entry.name)"
        }
    }

    private func triggerEntryUpdate(_ entry: StoreAppEntry, isSelf: Bool) {
        if isSelf && viewModel.storeUpdate.action != nil {
            viewModel.applyStoreUpdate()
            return
        }
        if entry.kind == .githubRelease {
            viewModel.updateGithubApp(entryID: entry.id, displayName: entry.name)
        } else if entry.kind == .flake, let inputName = entry.inputName, !inputName.isEmpty {
            viewModel.updateSingleInput(inputName, displayName: entry.name, targetID: entry.id)
        } else {
            viewModel.updateSingleInput("nixpkgs", displayName: entry.name, targetID: entry.id)
        }
    }

    private func sourceFileName(_ source: ExternalPackageSource) -> String {
        URL(fileURLWithPath: source.sourcePath).lastPathComponent
    }

    private func openExternalSourceFile(_ source: ExternalPackageSource) {
        let expanded = NSString(string: source.sourcePath).expandingTildeInPath
        NSWorkspace.shared.open(URL(fileURLWithPath: expanded))
    }

    private func revealExternalSourceFile(_ source: ExternalPackageSource) {
        let expanded = NSString(string: source.sourcePath).expandingTildeInPath
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: expanded)])
    }
}
