import AppKit
import SwiftUI

enum InstalledFilterMode: String, CaseIterable, Identifiable {
    case storeManaged = "Nix App Store"
    case allPackages = "All Flake Packages"
    case guiOnly = "GUI Apps"

    var id: String { rawValue }
}

private final class InstalledViewState: ObservableObject {
    @Published var filterMode: InstalledFilterMode = .storeManaged
    @Published var filterText: String = ""
}

struct InstalledView: View {
    @ObservedObject var viewModel: StoreViewModel
    @StateObject private var state = InstalledViewState()

    private let appColumns = [
        GridItem(.adaptive(minimum: 320, maximum: 460), spacing: 24)
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Installed")
                            .font(.largeTitle.bold())
                        Text("Manage, launch, update, or remove apps in your Nix configuration.")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                    Button {
                        viewModel.refreshLocalState()
                    } label: {
                        Label("Refresh", systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(TintedCapsuleButtonStyle(variant: .neutral))
                    .disabled(viewModel.isBusy)
                }

                HStack(spacing: 12) {
                    PillSegmentedControl(
                        options: InstalledFilterMode.allCases,
                        selection: $state.filterMode,
                        title: \.rawValue
                    )

                    Spacer(minLength: 12)

                    CapsuleFilterField(placeholder: "Filter installed...", text: $state.filterText)
                        .frame(width: 220)
                }

                switch state.filterMode {
                case .storeManaged:
                    managedManifestList
                case .allPackages:
                    evaluatedPackagesList(guiOnly: false)
                case .guiOnly:
                    evaluatedPackagesList(guiOnly: true)
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 12)
            .padding(.bottom, 28)
        }
    }

    private var filteredManifestApps: [StoreAppEntry] {
        let query = state.filterText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return viewModel.manifest.apps }
        return viewModel.manifest.apps.filter {
            $0.name.lowercased().contains(query) || $0.sourceSummary.lowercased().contains(query)
        }
    }

    private var filteredExternalSources: [(source: ExternalPackageSource, result: ExternalSourceCheckResult?)] {
        let query = state.filterText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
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
        let query = state.filterText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return viewModel.migratableStandaloneApps }
        return viewModel.migratableStandaloneApps.filter {
            $0.appName.lowercased().contains(query)
                || $0.catalogName.lowercased().contains(query)
                || $0.catalogAttr.lowercased().contains(query)
        }
    }

    @ViewBuilder
    private var managedManifestList: some View {
        let hasContent = !filteredManifestApps.isEmpty
            || !filteredExternalSources.isEmpty
            || !filteredMigratableApps.isEmpty
            || !viewModel.duplicates.isEmpty
        if !hasContent {
            VStack(spacing: 12) {
                Image(systemName: "shippingbox")
                    .font(.system(size: 38))
                    .foregroundColor(.secondary)
                Text(viewModel.manifest.apps.isEmpty ? "No apps installed via Nix App Store yet" : "No matching apps")
                    .font(.headline)
                Text("Browse Discover or click a nix-app-store:// link to install apps declaratively.")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 420)
                if viewModel.manifest.apps.isEmpty {
                    Button("Browse Discover") {
                        viewModel.selectedTab = .discover
                    }
                    .buttonStyle(TintedCapsuleButtonStyle(variant: .accent))
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 64)
        } else {
            LazyVStack(alignment: .leading, spacing: 26) {
                if !viewModel.duplicates.isEmpty {
                    duplicatesBanner
                }

                if !filteredManifestApps.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        sectionHeader("Nix App Store (\(filteredManifestApps.count))")
                        LazyVGrid(columns: appColumns, alignment: .leading, spacing: 20) {
                            ForEach(filteredManifestApps) { entry in
                                manifestCard(entry)
                            }
                        }
                    }
                }

                if !filteredMigratableApps.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        sectionHeader("Standalone Apps Available in Nix (\(filteredMigratableApps.count))")
                        LazyVGrid(columns: appColumns, alignment: .leading, spacing: 20) {
                            ForEach(filteredMigratableApps) { cand in
                                migratableCard(cand)
                            }
                        }
                    }
                }

                ForEach(filteredExternalSources, id: \.source.id) { source, result in
                    externalSourceSection(source: source, result: result)
                }
            }
        }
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
                .disabled(viewModel.isBusy)
            }
            Divider()

            if let result {
                if let err = result.errorMessage, !err.isEmpty {
                    Label(err, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundColor(.red)
                        .padding(.vertical, 8)
                } else {
                    let installedPkgs = result.packages.filter { pkg in
                        guard pkg.isInstalled else { return false }
                        let q = state.filterText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                        if q.isEmpty || source.name.lowercased().contains(q) { return true }
                        return pkg.pname.lowercased().contains(q)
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
                Text("Run Check Now in Updates to scan this external source.")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .padding(.vertical, 8)
            }
        }
    }

    private func externalPackageRow(_ pkg: ExternalSourcePackage, source: ExternalPackageSource) -> some View {
        let isUpdatingSource = viewModel.isBusy && viewModel.activeTargetID == source.id
        return HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.primary.opacity(0.06))
                Image(systemName: "terminal")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(.secondary)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                Text(pkg.pname)
                    .font(.system(size: 13.5, weight: .semibold))
                if pkg.hasUpdate {
                    Text("\(pkg.currentVersion) → \(pkg.availableVersion)")
                        .font(.system(.caption, design: .monospaced))
                        .foregroundColor(.accentColor)
                } else if !pkg.currentVersion.isEmpty {
                    Text(pkg.currentVersion)
                        .font(.system(.caption, design: .monospaced))
                        .foregroundColor(.secondary)
                }
            }

            Spacer()

            HStack(spacing: 6) {
                if pkg.hasUpdate || isUpdatingSource {
                    updatePillButton(isUpdating: isUpdatingSource) {
                        viewModel.updateExternalSource(source)
                    }
                }

                Button {
                    openExternalSourceFile(source)
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 13.5))
                }
                .buttonStyle(SubtleIconButtonStyle(tint: .secondary))
                .help("Open \(sourceFileName(source)) to remove \(pkg.pname)")

                Menu {
                    Button {
                        openExternalSourceFile(source)
                    } label: {
                        Label("Remove in \(sourceFileName(source))...", systemImage: "trash")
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
            .buttonStyle(TintedCapsuleButtonStyle(variant: .destructive))
            .disabled(viewModel.isBusy)
        }
        .padding(14)
        .background(Color.orange.opacity(0.10))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.orange.opacity(0.30), lineWidth: 1)
        )
        .cornerRadius(12)
    }

    private func migratableCard(_ candidate: StandaloneAppCandidate) -> some View {
        let isMigrating = viewModel.isBusy && viewModel.activeTargetID == candidate.id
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

            Button {
                viewModel.pendingMigrateToNix = candidate
            } label: {
                if isMigrating {
                    HStack(spacing: 5) {
                        ProgressView().controlSize(.mini)
                        Text("Moving...")
                    }
                } else {
                    Text("Move to Nix")
                }
            }
            .buttonStyle(TintedCapsuleButtonStyle(variant: .accent))
            .disabled(viewModel.isBusy)
        }
        .padding(.vertical, 4)
    }

    private func sectionHeader(_ title: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundColor(.secondary)
            Divider()
        }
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

    private func installedVersion(for entry: StoreAppEntry, matched: AppUpdateItem?, bundle: String?) -> String? {
        if let ver = matched?.currentVersion, !ver.isEmpty {
            return ver
        }
        if entry.kind == .githubRelease, let ver = entry.releaseVersion, !ver.isEmpty {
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
        }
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
        let isThirdParty = entry.kind == .flake || entry.kind == .githubRelease
        let rowDuplicates = viewModel.duplicates.filter { $0.manifestEntryID == entry.id }
        let primaryDuplicate = rowDuplicates.first
        let isUpdatingThis = viewModel.isBusy && (
            viewModel.activeTargetID == entry.id
            || (entry.kind == .flake && entry.inputName?.isEmpty == false && viewModel.activeTargetID == entry.inputName)
        )
        let hasUpdate = (matched?.hasUpdate == true) || (isSelf && viewModel.storeUpdate.action != nil)
        let version = installedVersion(for: entry, matched: matched, bundle: bundle)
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
                    Image(systemName: entry.kind == .githubRelease ? "arrow.down.circle.fill" : (entry.kind == .flake ? "link.circle.fill" : "terminal.fill"))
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
                    if let matched, matched.hasUpdate, !matched.currentVersion.isEmpty {
                        Text("This app · v\(matched.currentVersion) → v\(matched.availableVersion)")
                            .font(.caption)
                            .foregroundColor(.accentColor)
                            .lineLimit(1)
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
                } else {
                    if let matched, matched.hasUpdate, !matched.currentVersion.isEmpty {
                        Text("v\(matched.currentVersion) → v\(matched.availableVersion)")
                            .font(.caption.weight(.medium))
                            .foregroundColor(.accentColor)
                            .lineLimit(1)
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
            }

            Spacer(minLength: 8)

            HStack(spacing: 6) {
                // Primary Applite-style pill button:
                // - "Update" if an update is available
                // - "Check for Updates" for this app itself (never "Open")
                // - "Open" for installed GUI apps
                // - Trash icon button for non-GUI CLI programs
                if hasUpdate || isUpdatingThis {
                    updatePillButton(isUpdating: isUpdatingThis) {
                        triggerEntryUpdate(entry, isSelf: isSelf)
                    }
                } else if isSelf {
                    Button {
                        viewModel.checkStoreUpdate()
                    } label: {
                        if viewModel.storeUpdate.checking {
                            HStack(spacing: 5) {
                                ProgressView().controlSize(.mini)
                                Text("Checking...")
                            }
                        } else {
                            Text("Check for Updates")
                        }
                    }
                    .buttonStyle(TintedCapsuleButtonStyle(variant: .accent))
                    .disabled(viewModel.isBusy || viewModel.storeUpdate.checking)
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
                    .disabled(viewModel.isBusy)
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
                .disabled(viewModel.isBusy)
            }
        }
        .padding(.vertical, 4)
        .help(cleanSourceLabel(for: entry))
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

    private func updatePillButton(label: String = "Update", isUpdating: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            if isUpdating {
                HStack(spacing: 5) {
                    ProgressView().controlSize(.mini)
                    Text("Updating...")
                }
            } else {
                Text(label)
            }
        }
        .buttonStyle(TintedCapsuleButtonStyle(variant: .accent))
        .disabled(viewModel.isBusy)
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

    @ViewBuilder
    private func evaluatedPackagesList(guiOnly: Bool) -> some View {
        if let result = viewModel.checkResult {
            let q = state.filterText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let filtered = result.items.filter { item in
                if guiOnly && !item.isGUIApp { return false }
                if q.isEmpty { return true }
                return item.pname.lowercased().contains(q)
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
                Text("Run Check Now to evaluate all packages in \(viewModel.config.flakePath)#\(viewModel.config.hostName).")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                Button("Scan Flake Packages") {
                    viewModel.checkForUpdates()
                }
                .buttonStyle(TintedCapsuleButtonStyle(variant: .accent))
                .disabled(viewModel.isBusy)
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

            VStack(alignment: .leading, spacing: 2) {
                Text(item.pname)
                    .font(.system(size: 13.5, weight: .semibold))
                if item.hasUpdate {
                    Text("\(item.currentVersion) → \(item.availableVersion)")
                        .font(.system(.caption, design: .monospaced))
                        .foregroundColor(.accentColor)
                } else {
                    Text(item.currentVersion.isEmpty ? "installed" : "v\(item.currentVersion)")
                        .font(.system(.caption, design: .monospaced))
                        .foregroundColor(.secondary)
                }
            }

            Spacer()

            HStack(spacing: 6) {
                if item.hasUpdate, let entry = matchedEntry {
                    updatePillButton(isUpdating: viewModel.isBusy && viewModel.activeTargetID == entry.id) {
                        triggerEntryUpdate(entry, isSelf: isSelf)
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
                    .disabled(viewModel.isBusy)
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
                    .disabled(viewModel.isBusy)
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
}

struct UpdatesView: View {
    @ObservedObject var viewModel: StoreViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(alignment: .center, spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Updates")
                            .font(.largeTitle.bold())
                        Text(lastCheckedSubtitle)
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                    Button("Check Now") {
                        viewModel.checkForUpdates()
                    }
                    .buttonStyle(TintedCapsuleButtonStyle(variant: .neutral))
                    .disabled(viewModel.isBusy)

                    if viewModel.checkResult?.hasAnyUpdate ?? false {
                        Button("Update All") {
                            viewModel.updateAll()
                        }
                        .buttonStyle(TintedCapsuleButtonStyle(variant: .accent))
                        .disabled(viewModel.isBusy)
                    }
                }

                storeUpdateRow

                if let result = viewModel.checkResult {
                    let flakeUpdates = result.updatesAvailable
                    let extUpdates = result.externalUpdatesAvailable
                    if !flakeUpdates.isEmpty || !extUpdates.isEmpty {
                        LazyVStack(alignment: .leading, spacing: 22) {
                            if !flakeUpdates.isEmpty {
                                VStack(alignment: .leading, spacing: 0) {
                                    updatesSectionHeader("Apps & Packages (\(flakeUpdates.count))")
                                    ForEach(Array(flakeUpdates.enumerated()), id: \.element.id) { idx, item in
                                        updateItemRow(item)
                                        if idx < flakeUpdates.count - 1 {
                                            Divider()
                                        }
                                    }
                                }
                            }
                            ForEach(result.externalSources) { ext in
                                if !ext.updatesAvailable.isEmpty {
                                    VStack(alignment: .leading, spacing: 0) {
                                        updatesSectionHeader("\(ext.sourceName) (External)")
                                        ForEach(Array(ext.updatesAvailable.enumerated()), id: \.element.id) { idx, pkg in
                                            HStack(spacing: 12) {
                                                ZStack {
                                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                                        .fill(Color.purple.opacity(0.14))
                                                    Image(systemName: "shippingbox.fill")
                                                        .foregroundColor(.purple)
                                                }
                                                .frame(width: 34, height: 34)
                                                VStack(alignment: .leading, spacing: 2) {
                                                    Text(pkg.pname).font(.headline)
                                                    Text("\(pkg.currentVersion) → \(pkg.availableVersion)")
                                                        .font(.system(.caption, design: .monospaced))
                                                        .foregroundColor(.accentColor)
                                                }
                                                Spacer()
                                                if let source = viewModel.externalSources.first(where: { $0.id == ext.sourceID }) {
                                                    let isUpdating = viewModel.isBusy && viewModel.activeTargetID == source.id
                                                    Button {
                                                        viewModel.updateExternalSource(source)
                                                    } label: {
                                                        updateRowLabel("Update", isUpdating: isUpdating)
                                                    }
                                                    .buttonStyle(TintedCapsuleButtonStyle(variant: .accent))
                                                    .disabled(viewModel.isBusy)
                                                }
                                            }
                                            .padding(.vertical, 8)
                                            if idx < ext.updatesAvailable.count - 1 {
                                                Divider()
                                            }
                                        }
                                    }
                                } else if let err = ext.errorMessage, !err.isEmpty {
                                    VStack(alignment: .leading, spacing: 6) {
                                        updatesSectionHeader("\(ext.sourceName) (External)")
                                        Label(err, systemImage: "exclamationmark.triangle.fill")
                                            .font(.caption)
                                            .foregroundColor(.red)
                                    }
                                }
                            }
                        }
                    } else if result.flakeLockChanged {
                        VStack(spacing: 12) {
                            Image(systemName: "arrow.triangle.2.circlepath.circle.fill")
                                .font(.system(size: 38))
                                .foregroundColor(.accentColor)
                            Text("Flake inputs have newer revisions")
                                .font(.headline)
                            Text("Core flake inputs (such as nix-darwin or nixpkgs) have newer commits even though top-level app version numbers did not change.")
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                                .multilineTextAlignment(.center)
                                .frame(maxWidth: 440)
                            Button("Update All") {
                                viewModel.updateAll()
                            }
                            .buttonStyle(TintedCapsuleButtonStyle(variant: .accent))
                            .disabled(viewModel.isBusy)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 56)
                    } else {
                        let extCount = result.externalSources.reduce(0) { $0 + $1.packages.count }
                        VStack(spacing: 12) {
                            Image(systemName: "checkmark.seal.fill")
                                .font(.system(size: 40))
                                .foregroundColor(.green)
                            Text("All apps are up to date")
                                .font(.headline)
                            Text("Checked \(result.items.count + extCount) package(s) in \(viewModel.config.flakePath) and \(viewModel.externalSources.count) external source(s).")
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 56)
                    }
                } else {
                    VStack(spacing: 12) {
                        Image(systemName: "arrow.down.circle")
                            .font(.system(size: 40))
                            .foregroundColor(.secondary)
                        Text("Check for Nix Updates")
                            .font(.headline)
                        Text("Nix App Store evaluates your flake in an isolated temporary copy so your flake.lock is never modified until you choose to update.")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: 440)
                        Button("Check Now") {
                            viewModel.checkForUpdates()
                        }
                        .buttonStyle(TintedCapsuleButtonStyle(variant: .accent))
                        .disabled(viewModel.isBusy)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 56)
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 12)
            .padding(.bottom, 28)
        }
        .task {
            if !viewModel.storeUpdate.checked && !viewModel.storeUpdate.checking && !viewModel.isBusy {
                viewModel.checkStoreUpdate()
            }
        }
    }

    private func updatesSectionHeader(_ title: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundColor(.secondary)
            Divider()
        }
        .padding(.bottom, 2)
    }

    private var lastCheckedSubtitle: String {
        guard let checkedAt = viewModel.checkResult?.checkedAt, !checkedAt.isEmpty else {
            return "Not checked yet"
        }
        return "Last checked \(checkedAt)"
    }

    private var storeUpdateRow: some View {
        HStack(spacing: 14) {
            if !viewModel.selfBundlePath.isEmpty {
                Image(nsImage: AppIconStore.shared.bundleIcon(forPath: viewModel.selfBundlePath))
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 40, height: 40)
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.accentColor.opacity(0.14))
                    Image(systemName: "shippingbox.fill")
                        .foregroundColor(.accentColor)
                }
                .frame(width: 40, height: 40)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text("Nix App Store")
                    .font(.headline)
                Text(viewModel.storeUpdate.message)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Spacer()

            if viewModel.storeUpdate.checking {
                ProgressView().controlSize(.small)
            } else if let action = viewModel.storeUpdate.action {
                switch action {
                case .updateInput:
                    Button("Update via Nix") {
                        viewModel.applyStoreUpdate()
                    }
                    .buttonStyle(TintedCapsuleButtonStyle(variant: .accent))
                    .disabled(viewModel.isBusy)
                case .restart:
                    Button("Update and restart") {
                        viewModel.applyStoreUpdate()
                    }
                    .buttonStyle(TintedCapsuleButtonStyle(variant: .accent))
                    .disabled(viewModel.isBusy)
                }
            } else {
                Button("Check for Updates") {
                    viewModel.checkStoreUpdate()
                }
                .buttonStyle(TintedCapsuleButtonStyle(variant: .neutral))
                .disabled(viewModel.isBusy)
            }
        }
        .padding(14)
        .background(Color.primary.opacity(0.04))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.primary.opacity(0.08), lineWidth: 0.75)
        )
        .cornerRadius(12)
    }

    private func updateItemRow(_ item: AppUpdateItem) -> some View {
        let targetKey = item.manifestEntryID ?? item.flakeInputName ?? item.id
        let isUpdatingThis = viewModel.isBusy && (
            viewModel.activeTargetID == targetKey
            || (item.flakeInputName?.isEmpty == false && viewModel.activeTargetID == item.flakeInputName)
        )

        let resolvedBundlePath: String? = {
            if let bpath = item.appBundlePath, !bpath.isEmpty,
               FileManager.default.fileExists(atPath: bpath) {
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

            VStack(alignment: .leading, spacing: 2) {
                Text(item.pname).font(.headline)
                Text("\(item.currentVersion) → \(item.availableVersion)")
                    .font(.system(.caption, design: .monospaced))
                    .foregroundColor(.accentColor)
            }

            Spacer()

            if item.source == "github", let entryID = item.manifestEntryID, !entryID.isEmpty {
                Button {
                    viewModel.updateGithubApp(entryID: entryID, displayName: item.pname)
                } label: {
                    updateRowLabel("Update", isUpdating: isUpdatingThis)
                }
                .buttonStyle(TintedCapsuleButtonStyle(variant: .accent))
                .disabled(viewModel.isBusy)
            } else if let inputName = item.flakeInputName, !inputName.isEmpty, inputName != "nixpkgs" {
                Button {
                    viewModel.updateSingleInput(inputName, displayName: item.pname, targetID: targetKey)
                } label: {
                    updateRowLabel("Update", isUpdating: isUpdatingThis)
                }
                .buttonStyle(TintedCapsuleButtonStyle(variant: .accent))
                .disabled(viewModel.isBusy)
            } else {
                Button {
                    viewModel.updateSingleInput("nixpkgs", displayName: "nixpkgs apps", targetID: targetKey)
                } label: {
                    updateRowLabel("Update nixpkgs", isUpdating: isUpdatingThis)
                }
                .buttonStyle(TintedCapsuleButtonStyle(variant: .accent))
                .disabled(viewModel.isBusy)
            }
        }
        .padding(.vertical, 8)
    }

    @ViewBuilder
    private func updateRowLabel(_ title: String, isUpdating: Bool) -> some View {
        if isUpdating {
            HStack(spacing: 5) {
                ProgressView().controlSize(.mini)
                Text("Updating...")
            }
        } else {
            Text(title)
        }
    }
}
