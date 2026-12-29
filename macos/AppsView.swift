import AppKit
import SwiftUI

enum InstalledFilterMode: String, CaseIterable, Identifiable {
    case storeManaged = "Nix App Store"
    case allPackages = "All Flake Packages"
    case guiOnly = "GUI Apps"

    var id: String { rawValue }
}

private final class AppsViewState: ObservableObject {
    @Published var filterMode: InstalledFilterMode = .storeManaged
    @Published var showFlakeInputsWithApps: Bool = false
    @Published var showIndirectFlakeInputs: Bool = false
}

struct AppsView: View {
    @ObservedObject var viewModel: StoreViewModel
    @State private var pendingToolRemoval: ToolRemoval?
    @StateObject private var state = AppsViewState()
    @FocusState private var isInputFocused: Bool

    private let appColumns = [
        GridItem(.adaptive(minimum: 320, maximum: 460), spacing: 24)
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                unifiedInputBar

                if !viewModel.envStatus.isReady {
                    setupReminderBanner
                }

                if showSearchResultsSection {
                    nixpkgsSearchResultsSection
                }

                if hasUpdatesSection {
                    updatesAvailableSection
                }

                if !viewModel.duplicates.isEmpty {
                    duplicatesBanner
                }

                HStack(spacing: 12) {
                    PillSegmentedControl(
                        options: InstalledFilterMode.allCases,
                        selection: $state.filterMode,
                        title: \.rawValue
                    )
                    Spacer()
                }

                switch state.filterMode {
                case .storeManaged:
                    managedManifestContent
                case .allPackages:
                    evaluatedPackagesList(guiOnly: false)
                case .guiOnly:
                    evaluatedPackagesList(guiOnly: true)
                }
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
        .onReceive(NotificationCenter.default.publisher(for: .focusUnifiedInput)) { _ in
            isInputFocused = true
        }
    }

    // MARK: - Unified Smart Input

    private var unifiedInputBar: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: inputLeadingSymbol)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(inputAccentColor)
                    .frame(width: 20)

                TextField(
                    "Search nixpkgs, paste a brew command / GitHub / Flake URL, or drop a .dmg…",
                    text: $viewModel.unifiedInput
                )
                .textFieldStyle(.plain)
                .font(.system(size: 14))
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
                    if let actionTitle = inputActionTitle {
                        Button(actionTitle) {
                            viewModel.submitUnifiedInput()
                        }
                        .buttonStyle(TintedCapsuleButtonStyle(tint: inputAccentColor, variant: .accent, compact: true))
                        .disabled(viewModel.isParsingInput)
                    }

                    Button {
                        viewModel.unifiedInput = ""
                        viewModel.liveSearchResults = []
                        viewModel.searchError = nil
                        viewModel.inputActionError = nil
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 14))
                            .foregroundColor(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help("Clear")
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .liquidGlassSurface(cornerRadius: 16, interactive: true)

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
    }

    private var inputLeadingSymbol: String {
        switch viewModel.detectedInputIntent {
        case .empty, .search: return "magnifyingglass"
        case .githubRepo: return "arrow.down.circle.fill"
        case .flakeRef: return "link.circle.fill"
        case .deepLink: return "bolt.circle.fill"
        case .dmgFile: return "externaldrive.fill"
        case .brewFormula: return "mug.fill"
        }
    }

    private var inputAccentColor: Color {
        switch viewModel.detectedInputIntent {
        case .empty, .search: return .secondary
        case .githubRepo, .deepLink, .dmgFile: return .accentColor
        case .flakeRef: return .purple
        case .brewFormula: return .orange
        }
    }

    private var inputActionTitle: String? {
        switch viewModel.detectedInputIntent {
        case .empty: return nil
        case .search: return "Search"
        case .githubRepo: return "Install Release"
        case .flakeRef: return "Install Flake"
        case .deepLink: return "Open Link"
        case .dmgFile: return "Inspect .dmg"
        case .brewFormula: return "Install via Nix"
        }
    }

    private var inputDetectedHint: String? {
        switch viewModel.detectedInputIntent {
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

    // MARK: - Updates Available (Pinned at Top)

    private var updatableManifestEntries: [StoreAppEntry] {
        filteredManifestApps.filter { entryHasUpdate($0) }
    }

    private var upToDateManifestEntries: [StoreAppEntry] {
        filteredManifestApps.filter { !entryHasUpdate($0) }
    }

    private var updatableNonManifestItems: [AppUpdateItem] {
        guard let result = viewModel.checkResult else { return [] }
        let manifestIDs = Set(viewModel.manifest.apps.map(\.id))
        let q = viewModel.searchFilterText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return result.updatesAvailable.filter { item in
            if let mid = item.manifestEntryID, manifestIDs.contains(mid) { return false }
            if q.isEmpty { return true }
            return item.pname.lowercased().contains(q)
        }
    }

    private var updatableExternalPackages: [(source: ExternalPackageSource, pkg: ExternalSourcePackage)] {
        guard let result = viewModel.checkResult else { return [] }
        let q = viewModel.searchFilterText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        var out: [(ExternalPackageSource, ExternalSourcePackage)] = []
        for ext in result.externalSources {
            guard let source = viewModel.externalSources.first(where: { $0.id == ext.sourceID }) else { continue }
            for pkg in ext.updatesAvailable {
                if q.isEmpty || pkg.pname.lowercased().contains(q) || source.name.lowercased().contains(q) {
                    out.append((source, pkg))
                }
            }
        }
        return out
    }

    private var hasSelfStoreUpdateCard: Bool {
        guard viewModel.hasSelfStoreUpdate else { return false }
        // Don't double-show if Nix App Store is already in updatableManifestEntries
        // or updatableNonManifestItems.
        if updatableManifestEntries.contains(where: { isSelfAppEntry($0, bundle: nil) }) {
            return false
        }
        if updatableNonManifestItems.contains(where: { $0.pname.lowercased() == "nix-app-store" }) {
            return false
        }
        return true
    }

    private var filteredFlakeInputUpdates: [FlakeInputUpdate] {
        guard let inputs = viewModel.checkResult?.flakeInputUpdates, !inputs.isEmpty else { return [] }
        let q = viewModel.searchFilterText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return inputs }
        return inputs.filter {
            $0.name.lowercased().contains(q)
                || $0.resolvedTitle.lowercased().contains(q)
                || $0.inputPath.lowercased().contains(q)
                || ($0.sourceLabel?.lowercased().contains(q) ?? false)
        }
    }

    private var hasUpdatesSection: Bool {
        hasSelfStoreUpdateCard
            || !updatableManifestEntries.isEmpty
            || !updatableNonManifestItems.isEmpty
            || !updatableExternalPackages.isEmpty
            || (viewModel.checkResult?.flakeLockChanged == true)
            || !filteredFlakeInputUpdates.isEmpty
    }

    private var updatesAvailableSection: some View {
        let totalShown = (hasSelfStoreUpdateCard ? 1 : 0)
            + updatableManifestEntries.count
            + updatableNonManifestItems.count
            + updatableExternalPackages.count
        let flakeInputs = filteredFlakeInputUpdates
        let directFlakeInputs = flakeInputs.filter(\.isDirect)
        let indirectFlakeInputs = flakeInputs.filter { !$0.isDirect }
        let headerTitle: String = {
            if totalShown > 0 {
                return "Updates Available (\(totalShown))"
            }
            if !flakeInputs.isEmpty {
                return "System Flake Updates (\(flakeInputs.count))"
            }
            return "System Flake Updates"
        }()

        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 10) {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.down.circle.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.accentColor)
                    Text(headerTitle)
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(.primary)
                }
                Spacer()
                let isUpdatingAll = viewModel.isActive(targetKey: "update-all")
                let isQueuedAll = viewModel.isQueued(targetKey: "update-all")
                if viewModel.checkResult?.hasAnyUpdate == true {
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
                            Text("Update All")
                        }
                    }
                    .buttonStyle(TintedCapsuleButtonStyle(variant: .accent, compact: true))
                    .disabled(isUpdatingAll || isQueuedAll)
                }
            }

            Divider()

            if hasSelfStoreUpdateCard {
                selfStoreUpdateCard
            }

            if !updatableManifestEntries.isEmpty {
                LazyVGrid(columns: appColumns, alignment: .leading, spacing: 20) {
                    ForEach(updatableManifestEntries) { entry in
                        manifestCard(entry)
                    }
                }
            }

            if !updatableNonManifestItems.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(updatableNonManifestItems.enumerated()), id: \.element.id) { idx, item in
                        nonManifestUpdateRow(item)
                        if idx < updatableNonManifestItems.count - 1 {
                            Divider()
                        }
                    }
                }
            }

            if !updatableExternalPackages.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(updatableExternalPackages.enumerated()), id: \.element.pkg.id) { idx, pair in
                        externalPackageRow(pair.pkg, source: pair.source)
                        if idx < updatableExternalPackages.count - 1 {
                            Divider()
                        }
                    }
                }
            }

            if totalShown == 0 && (viewModel.checkResult?.flakeLockChanged == true || !flakeInputs.isEmpty) {
                if !flakeInputs.isEmpty {
                    flakeInputUpdatesList(
                        directInputs: directFlakeInputs,
                        indirectInputs: indirectFlakeInputs
                    )
                } else {
                    HStack(spacing: 12) {
                        Image(systemName: "arrow.triangle.2.circlepath.circle.fill")
                            .font(.title2)
                            .foregroundColor(.accentColor)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Flake lockfile has newer revisions")
                                .font(.headline)
                            Text("Run Check Updates to inspect the exact flake inputs and commit revisions.")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        Spacer()
                    }
                }
            } else if totalShown > 0 && !flakeInputs.isEmpty {
                Divider()
                let previewList = (directFlakeInputs.isEmpty ? flakeInputs : directFlakeInputs)
                    .prefix(4)
                    .map(\.resolvedTitle)
                    .joined(separator: ", ")
                let suffix = flakeInputs.count > 4 ? ", +\(flakeInputs.count - 4) more" : ""
                VStack(alignment: .leading, spacing: 8) {
                    Button {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            state.showFlakeInputsWithApps.toggle()
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: state.showFlakeInputsWithApps ? "chevron.down" : "chevron.right")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundColor(.secondary)
                                .frame(width: 12)
                            Text("Flake inputs updated (\(flakeInputs.count))")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(.primary)
                            if !previewList.isEmpty {
                                Text("· \(previewList)\(suffix)")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                            }
                            Spacer()
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if state.showFlakeInputsWithApps {
                        flakeInputUpdatesList(
                            directInputs: directFlakeInputs,
                            indirectInputs: indirectFlakeInputs
                        )
                        .padding(.top, 2)
                    }
                }
            }
        }
        .padding(16)
        .translucentSurface(cornerRadius: 16, tint: .accentColor)
    }

    @ViewBuilder
    private func flakeInputUpdatesList(
        directInputs: [FlakeInputUpdate],
        indirectInputs: [FlakeInputUpdate]
    ) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            let primaryInputs = directInputs.isEmpty ? indirectInputs : directInputs
            ForEach(Array(primaryInputs.enumerated()), id: \.element.id) { idx, input in
                flakeInputUpdateRow(input)
                if idx < primaryInputs.count - 1 {
                    Divider()
                }
            }

            if !directInputs.isEmpty && !indirectInputs.isEmpty {
                Divider()
                    .padding(.vertical, 6)
                let indirectPreview = indirectInputs.prefix(4).map(\.resolvedTitle).joined(separator: ", ")
                let extra = indirectInputs.count > 4 ? ", +\(indirectInputs.count - 4) more" : ""
                Button {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        state.showIndirectFlakeInputs.toggle()
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: state.showIndirectFlakeInputs ? "chevron.down" : "chevron.right")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(.secondary)
                            .frame(width: 12)
                        Text("Indirect dependencies (\(indirectInputs.count))")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(.secondary)
                        Text("· \(indirectPreview)\(extra)")
                            .font(.caption)
                            .foregroundColor(.secondary.opacity(0.85))
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Spacer()
                    }
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if state.showIndirectFlakeInputs {
                    ForEach(Array(indirectInputs.enumerated()), id: \.element.id) { idx, input in
                        flakeInputUpdateRow(input)
                        if idx < indirectInputs.count - 1 {
                            Divider()
                        }
                    }
                }
            }
        }
    }

    private func parentLabel(for input: FlakeInputUpdate) -> String {
        let parts = input.inputPath.split(separator: "/").map(String.init)
        guard parts.count > 1 else { return "" }
        let parentParts = parts.dropLast().map { seg -> String in
            if let entry = viewModel.manifest.apps.first(where: { $0.inputName == seg }) {
                return entry.name
            }
            return seg
        }
        return parentParts.joined(separator: " / ")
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

    private func flakeInputUpdateRow(_ input: FlakeInputUpdate) -> some View {
        let bundlePath = flakeInputBundlePath(input)
        let isAdded = input.changeKind == "added"
        let isRemoved = input.changeKind == "removed"
        let tintColor: Color = isRemoved ? .red : (isAdded ? .green : (input.isDirect ? .accentColor : .secondary))

        return HStack(spacing: 12) {
            if let bpath = bundlePath {
                Image(nsImage: AppIconStore.shared.bundleIcon(forPath: bpath))
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 36, height: 36)
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(tintColor.opacity(0.14))
                    Image(systemName: input.isDirect ? "arrow.triangle.branch" : "point.3.connected.trianglepath.dotted")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(tintColor)
                }
                .frame(width: 36, height: 36)
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(input.resolvedTitle)
                        .font(.system(size: 14, weight: .semibold))
                        .lineLimit(1)

                    if let dn = input.displayName, !dn.isEmpty, dn != input.name {
                        Text(input.name)
                            .font(.system(.caption2, design: .monospaced))
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }

                    if !input.isDirect {
                        let parent = parentLabel(for: input)
                        if !parent.isEmpty {
                            Text("via \(parent)")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                        }
                    }

                    if isAdded || isRemoved {
                        Text(isAdded ? "Added" : "Removed")
                            .font(.caption2.weight(.semibold))
                            .foregroundColor(isAdded ? .green : .red)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill((isAdded ? Color.green : Color.red).opacity(0.14)))
                    }
                }

                if let source = input.sourceLabel, !source.isEmpty {
                    Text(source)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }

                HStack(spacing: 6) {
                    if isAdded, !input.shortNewVersion.isEmpty {
                        VersionTransitionLabel(oldVersion: "", newVersion: input.shortNewVersion)
                    } else if isRemoved, !input.shortOldVersion.isEmpty {
                        Text(input.shortOldVersion)
                            .font(.system(.caption, design: .monospaced))
                            .foregroundColor(.secondary)
                    } else if !input.shortNewVersion.isEmpty {
                        VersionTransitionLabel(oldVersion: input.shortOldVersion, newVersion: input.shortNewVersion)
                    }

                    if let dateStr = input.formattedDateTransition {
                        if !input.shortNewVersion.isEmpty || !input.shortOldVersion.isEmpty {
                            Text("·")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        Text(dateStr)
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                }
            }

            Spacer(minLength: 8)

            HStack(spacing: 8) {
                if let urlStr = input.compareUrl, !urlStr.isEmpty, let url = URL(string: urlStr) {
                    Button {
                        NSWorkspace.shared.open(url)
                    } label: {
                        HStack(spacing: 3) {
                            Text("Diff")
                            Image(systemName: "arrow.up.right")
                                .font(.system(size: 9.5, weight: .semibold))
                        }
                    }
                    .buttonStyle(TintedCapsuleButtonStyle(variant: .neutral, compact: true))
                    .help("View commits in browser")
                }

                if input.isDirect && !isRemoved {
                    let targetKey = input.name
                    let isUpdating = viewModel.isActive(targetKey: targetKey)
                    let isQueued = viewModel.isQueued(targetKey: targetKey)
                    queueAwareUpdateButton(
                        label: "Update",
                        targetKey: targetKey,
                        isUpdating: isUpdating,
                        isQueued: isQueued
                    ) {
                        viewModel.updateSingleInput(
                            input.name,
                            displayName: input.resolvedTitle,
                            targetID: targetKey
                        )
                    }
                }
            }
        }
        .padding(.vertical, 8)
    }

    private var selfStoreUpdateCard: some View {
        HStack(spacing: 14) {
            if !viewModel.selfBundlePath.isEmpty {
                Image(nsImage: AppIconStore.shared.bundleIcon(forPath: viewModel.selfBundlePath))
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 44, height: 44)
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.accentColor.opacity(0.16))
                    Image(systemName: "shippingbox.fill")
                        .foregroundColor(.accentColor)
                }
                .frame(width: 44, height: 44)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text("Nix App Store")
                    .font(.system(size: 14.5, weight: .semibold))
                if let transition = selfStoreUpdateVersionTransition {
                    VersionTransitionLabel(oldVersion: transition.old, newVersion: transition.new)
                } else {
                    Text(viewModel.storeUpdate.message)
                        .font(.caption.weight(.medium))
                        .foregroundColor(.accentColor)
                }
            }

            Spacer()

            if let action = viewModel.storeUpdate.action {
                switch action {
                case .updateInput:
                    Button("Update via Nix") {
                        viewModel.applyStoreUpdate()
                    }
                    .buttonStyle(TintedCapsuleButtonStyle(variant: .accent))
                case .restart:
                    Button("Update & Restart") {
                        viewModel.applyStoreUpdate()
                    }
                    .buttonStyle(TintedCapsuleButtonStyle(variant: .accent))
                }
            }
        }
    }

    private func nonManifestUpdateRow(_ item: AppUpdateItem) -> some View {
        let targetKey = item.flakeInputName ?? item.id
        let isUpdating = viewModel.isActive(targetKey: targetKey)
        let isQueued = viewModel.isQueued(targetKey: targetKey)
        let resolvedBundlePath: String? = {
            if let bpath = item.appBundlePath, !bpath.isEmpty, FileManager.default.fileExists(atPath: bpath) {
                return bpath
            }
            return viewModel.bundlePath(forAttr: item.pname, name: item.pname)
        }()

        return HStack(spacing: 12) {
            if let bpath = resolvedBundlePath {
                Image(nsImage: AppIconStore.shared.bundleIcon(forPath: bpath))
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 36, height: 36)
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.accentColor.opacity(0.14))
                    Image(systemName: item.isGUIApp ? "app.badge" : "shippingbox.fill")
                        .foregroundColor(.accentColor)
                }
                .frame(width: 36, height: 36)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(item.pname).font(.system(size: 14, weight: .semibold))
                VersionTransitionLabel(oldVersion: item.currentVersion, newVersion: item.availableVersion)
            }

            Spacer()

            queueAwareUpdateButton(
                label: (item.flakeInputName != nil && item.flakeInputName != "nixpkgs") ? "Update" : "Update nixpkgs",
                targetKey: targetKey,
                isUpdating: isUpdating,
                isQueued: isQueued
            ) {
                if let inputName = item.flakeInputName, !inputName.isEmpty, inputName != "nixpkgs" {
                    viewModel.updateSingleInput(inputName, displayName: item.pname, targetID: targetKey)
                } else {
                    viewModel.updateSingleInput("nixpkgs", displayName: "nixpkgs apps", targetID: targetKey)
                }
            }
        }
        .padding(.vertical, 8)
    }

    // MARK: - Filtered Collections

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

    // MARK: - Managed Manifest Content

    @ViewBuilder
    private var managedManifestContent: some View {
        let hasContent = !upToDateManifestEntries.isEmpty
            || !filteredExternalSources.isEmpty
            || !filteredMigratableApps.isEmpty
            || viewModel.homebrew.installed
            || hasUpdatesSection

        if !hasContent {
            VStack(spacing: 12) {
                Image(systemName: "shippingbox")
                    .font(.system(size: 38))
                    .foregroundColor(.secondary)
                Text(viewModel.manifest.apps.isEmpty ? "No apps installed via Nix App Store yet" : "No matching installed apps")
                    .font(.headline)
                Text("Search nixpkgs above, paste a GitHub repo or flake URL, or drop a .dmg file anywhere in this window.")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 440)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 56)
        } else {
            LazyVStack(alignment: .leading, spacing: 26) {
                if !upToDateManifestEntries.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        sectionHeader("Installed (\(upToDateManifestEntries.count))")
                        LazyVGrid(columns: appColumns, alignment: .leading, spacing: 20) {
                            ForEach(upToDateManifestEntries) { entry in
                                manifestCard(entry)
                            }
                        }
                    }
                }

                if !filteredMigratableApps.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(alignment: .center) {
                            Text("Standalone Apps Available in Nix (\(filteredMigratableApps.count))")
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(.secondary)
                            Spacer()
                            if filteredMigratableApps.count > 1 {
                                let remainingCount = filteredMigratableApps.filter {
                                    !viewModel.isActive(targetKey: $0.id) && !viewModel.isQueued(targetKey: $0.id)
                                }.count
                                if remainingCount > 0 {
                                    Button("Move All to Nix (\(remainingCount))") {
                                        for cand in filteredMigratableApps {
                                            viewModel.migrateStandaloneToNix(cand)
                                        }
                                    }
                                    .buttonStyle(TintedCapsuleButtonStyle(variant: .accent, compact: true))
                                }
                            }
                        }
                        Divider()

                        LazyVGrid(columns: appColumns, alignment: .leading, spacing: 20) {
                            ForEach(filteredMigratableApps) { cand in
                                migratableCard(cand)
                            }
                        }
                    }
                }

                if viewModel.homebrew.installed {
                    homebrewSection
                }

                ForEach(filteredExternalSources, id: \.source.id) { source, result in
                    externalSourceSection(source: source, result: result)
                }
            }
        }
    }

    // MARK: - Homebrew Migration Section

    @ViewBuilder
    private var homebrewSection: some View {
        if viewModel.homebrew.packages.isEmpty {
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
        } else if !filteredHomebrewPackages.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .center, spacing: 8) {
                    HStack(spacing: 6) {
                        Text("Homebrew (\(filteredHomebrewPackages.count))")
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(.secondary)
                        if viewModel.isScanningHomebrew {
                            ProgressView().controlSize(.mini)
                        }
                        if viewModel.homebrew.managedByNix {
                            Text("Managed by Nix")
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(Color.green.opacity(0.16)))
                                .foregroundColor(.green)
                        }
                    }

                    Spacer()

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
                    }
                }
                Divider()

                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(filteredHomebrewPackages.enumerated()), id: \.element.id) { idx, pkg in
                        homebrewPackageRow(pkg)
                        if idx < filteredHomebrewPackages.count - 1 {
                            Divider()
                        }
                    }
                }
            }
        }
    }

    private func homebrewPackageRow(_ pkg: HomebrewPackage) -> some View {
        let isMoving = viewModel.isActive(targetKey: pkg.id)
        let isQueued = viewModel.isQueued(targetKey: pkg.id)

        return HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Color.orange.opacity(0.12))
                Image(systemName: pkg.isCask ? "shippingbox.fill" : "terminal")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.orange)
            }
            .frame(width: 28, height: 28)

            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(pkg.name)
                        .font(.system(size: 13.5, weight: .semibold))
                        .lineLimit(1)
                    if !pkg.version.isEmpty {
                        Text(pkg.version)
                            .font(.system(.caption, design: .monospaced))
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                    if pkg.isCask {
                        Text("cask")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(Color.secondary.opacity(0.14)))
                            .foregroundColor(.secondary)
                    }
                    if !pkg.nixpkgsAttr.isEmpty {
                        Text("→ nixpkgs#\(pkg.nixpkgsAttr)")
                            .font(.system(.caption2, design: .monospaced))
                            .foregroundColor(.accentColor.opacity(0.85))
                            .lineLimit(1)
                    }
                }
                if !pkg.summary.isEmpty {
                    Text(pkg.summary)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 8)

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
        }
        .padding(.vertical, 6)
    }

    // MARK: - Cards & Rows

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

    private func migratableCard(_ candidate: StandaloneAppCandidate) -> some View {
        let isMoving = viewModel.isActive(targetKey: candidate.id)
        let isQueued = viewModel.isQueued(targetKey: candidate.id)

        return HStack(alignment: .center, spacing: 14) {
            Image(nsImage: AppIconStore.shared.bundleIcon(forPath: candidate.bundlePath))
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .frame(width: 48, height: 48)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(candidate.appName)
                        .font(.system(size: 14.5, weight: .semibold))
                        .lineLimit(1)
                    Text(candidate.locationLabel)
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(Color.secondary.opacity(0.14))
                        .foregroundColor(.secondary)
                        .clipShape(Capsule())
                }
                Text(candidate.summary)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(2)
            }

            Spacer(minLength: 8)

            if isMoving {
                Button {} label: {
                    HStack(spacing: 5) {
                        ProgressView().controlSize(.mini)
                        Text("Moving…")
                    }
                }
                .buttonStyle(TintedCapsuleButtonStyle(variant: .accent))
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
                .buttonStyle(TintedCapsuleButtonStyle(variant: .queued))
                .help("Queued for next Nix switch; click to cancel")
            } else {
                Button("Move to Nix") {
                    viewModel.migrateStandaloneToNix(candidate)
                }
                .buttonStyle(TintedCapsuleButtonStyle(variant: .accent))
                .help("Install nixpkgs#\(candidate.catalogAttr) and move \(candidate.bundlePath) to Trash")
            }
        }
        .padding(.vertical, 4)
    }

    private func manifestCard(_ entry: StoreAppEntry) -> some View {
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
        let rowDuplicates = viewModel.duplicates.filter { $0.manifestEntryID == entry.id }
        let primaryDuplicate = rowDuplicates.first
        let isBusyThis = viewModel.isActive(targetKey: entry.id)
            || (entry.kind == .flake && entry.inputName?.isEmpty == false && viewModel.isActive(targetKey: entry.inputName!))
        let isQueuedThis = viewModel.isQueued(targetKey: entry.id)
            || (entry.kind == .flake && entry.inputName?.isEmpty == false && viewModel.isQueued(targetKey: entry.inputName!))
        let hasUpdate = entryHasUpdate(entry)
        let version = installedVersion(for: entry, matched: matched, bundle: bundle)
        let updateTransition = updateVersionTransition(for: entry, matched: matched, bundle: bundle, isSelf: isSelf)
        let repoURL = githubURL(for: entry)

        return HStack(alignment: .center, spacing: 14) {
            if let bundle {
                Image(nsImage: AppIconStore.shared.bundleIcon(forPath: bundle))
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 48, height: 48)
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill((isThirdParty ? Color.purple : Color.accentColor).opacity(0.14))
                    Image(systemName: symbolForEntryKind(entry.kind))
                        .font(.system(size: 20, weight: .medium))
                        .foregroundColor(isThirdParty ? .purple : .accentColor)
                }
                .frame(width: 48, height: 48)
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(entry.name)
                        .font(.system(size: 14.5, weight: .semibold))
                        .lineLimit(1)
                    if let dup = primaryDuplicate {
                        Text("Duplicate in \(dup.locationLabel)")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1.5)
                            .background(Color.orange.opacity(0.16))
                            .foregroundColor(.orange)
                            .clipShape(Capsule())
                    }
                }

                if isSelf {
                    if let transition = updateTransition {
                        HStack(spacing: 4) {
                            Text("This app ·")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            VersionTransitionLabel(oldVersion: transition.old, newVersion: transition.new)
                        }
                    } else if let version {
                        Text("This app · v\(version)")
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    } else {
                        Text("This app")
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                } else if let transition = updateTransition {
                    VersionTransitionLabel(oldVersion: transition.old, newVersion: transition.new)
                } else if let desc = entry.description, !desc.isEmpty {
                    Text(desc)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(2)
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
            }

            Spacer(minLength: 8)

            HStack(spacing: 6) {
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
                    .buttonStyle(TintedCapsuleButtonStyle(variant: .neutral))
                    .disabled(isCheckingSelf)
                } else if let bundle {
                    Button("Open") {
                        viewModel.openApp(at: bundle)
                    }
                    .buttonStyle(TintedCapsuleButtonStyle(variant: .accent))
                } else {
                    Button {
                        viewModel.pendingRemovalEntry = entry
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 14))
                    }
                    .buttonStyle(SubtleIconButtonStyle(tint: .secondary))
                    .help("Remove \(entry.name)")
                }

                Menu {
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
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.secondary)
                        .frame(width: 28, height: 28)
                        .contentShape(Circle())
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
            }
        }
        .padding(.vertical, 4)
        .help(cleanSourceLabel(for: entry))
    }

    private func externalSourceSection(
        source: ExternalPackageSource,
        result: ExternalSourceCheckResult?
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 8) {
                Text("\(source.name) (External)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(.secondary)
                Spacer()
                Button {
                    openExternalSourceFile(source)
                } label: {
                    Label("Edit Nix File", systemImage: "doc.text")
                }
                .buttonStyle(TintedCapsuleButtonStyle(variant: .neutral, compact: true))
                .help("Open \(source.sourcePath) to add or remove packages")

                Button {
                    viewModel.pendingExternalSourceRemoval = source
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 13))
                }
                .buttonStyle(SubtleIconButtonStyle(tint: .secondary))
                .help("Stop tracking \(source.name)")
            }
            Divider()

            if let result {
                if let err = result.errorMessage, !err.isEmpty {
                    Label(err, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundColor(.red)
                        .padding(.vertical, 8)
                } else {
                    let installedPkgs = result.packages
                        .filter { pkg in
                            guard pkg.isInstalled else { return false }
                            let q = viewModel.searchFilterText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                            if q.isEmpty || source.name.lowercased().contains(q) { return true }
                            return pkg.pname.lowercased().contains(q)
                        }
                        .sorted { lhs, rhs in
                            if lhs.hasUpdate != rhs.hasUpdate { return lhs.hasUpdate }
                            return lhs.pname.localizedCaseInsensitiveCompare(rhs.pname) == .orderedAscending
                        }
                    if installedPkgs.isEmpty {
                        Text("No installed packages found in this external source.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .padding(.vertical, 8)
                    } else {
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(Array(installedPkgs.enumerated()), id: \.element.id) { idx, pkg in
                                externalPackageRow(pkg, source: source)
                                if idx < installedPkgs.count - 1 {
                                    Divider()
                                }
                            }
                        }
                    }
                }
            } else {
                Text("Click Check Updates in the toolbar to scan this external source.")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .padding(.vertical, 8)
            }
        }
    }

    private func externalPackageRow(_ pkg: ExternalSourcePackage, source: ExternalPackageSource) -> some View {
        let tool = ToolRemoval(source: source, name: pkg.pname)
        let canRemove = tool.supported
        let isUpdating = viewModel.isActive(targetKey: source.id)
        let isQueued = viewModel.isQueued(targetKey: source.id)

        return HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Color.primary.opacity(0.06))
                Image(systemName: "terminal")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.secondary)
            }
            .frame(width: 28, height: 28)

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(pkg.pname)
                    .font(.system(size: 13.5, weight: .semibold))
                    .lineLimit(1)
                if pkg.hasUpdate {
                    VersionTransitionLabel(oldVersion: pkg.currentVersion, newVersion: pkg.availableVersion)
                } else if !pkg.currentVersion.isEmpty {
                    Text(pkg.currentVersion)
                        .font(.system(.caption, design: .monospaced))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer()

            HStack(spacing: 6) {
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

                Button {
                    pendingToolRemoval = tool
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 13.5))
                }
                .buttonStyle(SubtleIconButtonStyle(tint: .secondary))
                .disabled(!canRemove || isUpdating || isQueued)
                .help(canRemove ? "Remove \(pkg.pname)" : "Use Edit Nix File to remove this tool")

                Menu {
                    Button {
                        pendingToolRemoval = tool
                    } label: {
                        Label("Remove \(pkg.pname)…", systemImage: "trash")
                    }
                    .disabled(!canRemove || isUpdating || isQueued)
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
        }
        .padding(.vertical, 7)
    }

    // MARK: - Evaluated Flake Packages List (Updates Sorted to Top)

    @ViewBuilder
    private func evaluatedPackagesList(guiOnly: Bool) -> some View {
        if let result = viewModel.checkResult {
            let q = viewModel.searchFilterText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let filtered = result.items
                .filter { item in
                    if guiOnly && !item.isGUIApp { return false }
                    if q.isEmpty { return true }
                    return item.pname.lowercased().contains(q)
                }
                .sorted { lhs, rhs in
                    if lhs.hasUpdate != rhs.hasUpdate { return lhs.hasUpdate }
                    return lhs.pname.localizedCaseInsensitiveCompare(rhs.pname) == .orderedAscending
                }

            if filtered.isEmpty {
                Text(guiOnly ? "No GUI .app bundles detected in flake." : "No packages matched.")
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 64)
            } else {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(filtered.enumerated()), id: \.element.id) { idx, item in
                        evaluatedPackageRow(item)
                        if idx < filtered.count - 1 {
                            Divider()
                        }
                    }
                }
            }
        } else {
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
            .padding(.vertical, 64)
        }
    }

    private func evaluatedPackageRow(_ item: AppUpdateItem) -> some View {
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

        return HStack(spacing: 12) {
            if let bpath = resolvedBundlePath {
                Image(nsImage: AppIconStore.shared.bundleIcon(forPath: bpath))
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 34, height: 34)
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.primary.opacity(0.06))
                    Image(systemName: item.isGUIApp ? "app.fill" : "terminal")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.secondary)
                }
                .frame(width: 34, height: 34)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(item.pname)
                    .font(.system(size: 13.5, weight: .semibold))
                if item.hasUpdate {
                    VersionTransitionLabel(oldVersion: item.currentVersion, newVersion: item.availableVersion)
                } else {
                    Text(item.currentVersion.isEmpty ? "installed" : "v\(item.currentVersion)")
                        .font(.system(.caption, design: .monospaced))
                        .foregroundColor(.secondary)
                }
            }

            Spacer()

            HStack(spacing: 6) {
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
                } else if let entry = matchedEntry, !item.isGUIApp {
                    Button {
                        viewModel.pendingRemovalEntry = entry
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 13.5))
                    }
                    .buttonStyle(SubtleIconButtonStyle(tint: .secondary))
                    .help("Remove \(entry.name)")
                }

                if matchedEntry != nil || resolvedBundlePath != nil {
                    Menu {
                        if let bpath = resolvedBundlePath {
                            Button {
                                NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: bpath)])
                            } label: {
                                Label("Reveal in Finder", systemImage: "folder")
                            }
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
                        }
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
                } else {
                    Button {
                        let flakeFile = URL(fileURLWithPath: NSString(string: viewModel.config.flakePath).expandingTildeInPath)
                            .appendingPathComponent("flake.nix")
                        NSWorkspace.shared.open(flakeFile)
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 13.5))
                    }
                    .buttonStyle(SubtleIconButtonStyle(tint: .secondary))
                    .help("Open flake.nix to remove \(item.pname)")
                }
            }
        }
        .padding(.vertical, 8)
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
            .buttonStyle(TintedCapsuleButtonStyle(variant: .accent))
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
            .buttonStyle(TintedCapsuleButtonStyle(variant: .queued))
            .help("Click to cancel from queue")
        } else if isQueuedAll {
            Button {} label: {
                HStack(spacing: 4) {
                    Image(systemName: "clock")
                        .font(.system(size: 10.5, weight: .semibold))
                    Text("Queued")
                }
            }
            .buttonStyle(TintedCapsuleButtonStyle(variant: .queued))
            .disabled(true)
        } else {
            Button(label, action: action)
                .buttonStyle(TintedCapsuleButtonStyle(variant: .accent))
        }
    }

    private func sectionHeader(_ title: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundColor(.secondary)
            Divider()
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
