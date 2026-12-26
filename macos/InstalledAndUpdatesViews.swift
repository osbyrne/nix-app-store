import AppKit
import SwiftUI

enum RowActionButtonVariant {
    case primary
    case secondary
    case destructive
}

struct RowActionButtonStyle: ButtonStyle {
    let variant: RowActionButtonVariant
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .semibold))
            .foregroundColor(foregroundColor)
            .padding(.horizontal, 11)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(backgroundColor(isPressed: configuration.isPressed))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .stroke(borderColor, lineWidth: variant == .secondary ? 0.75 : 0)
            )
            .opacity(isEnabled ? 1.0 : 0.55)
            .scaleEffect(configuration.isPressed ? 0.97 : 1.0)
            .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
            .animation(.easeOut(duration: 0.1), value: isHovered)
            .onHover { hovering in
                isHovered = hovering
            }
    }

    private var foregroundColor: Color {
        switch variant {
        case .primary, .destructive:
            return .white
        case .secondary:
            return .primary
        }
    }

    private func backgroundColor(isPressed: Bool) -> Color {
        switch variant {
        case .primary:
            if isPressed { return Color.accentColor.opacity(0.82) }
            if isHovered { return Color.accentColor.opacity(0.92) }
            return Color.accentColor
        case .destructive:
            if isPressed { return Color.red.opacity(0.80) }
            if isHovered { return Color.red.opacity(0.92) }
            return Color.red
        case .secondary:
            if isPressed { return Color.primary.opacity(0.14) }
            if isHovered { return Color.primary.opacity(0.10) }
            return Color.primary.opacity(0.06)
        }
    }

    private var borderColor: Color {
        switch variant {
        case .secondary:
            return Color.primary.opacity(0.14)
        case .primary, .destructive:
            return .clear
        }
    }
}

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

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center) {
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
                .disabled(viewModel.isBusy)
            }

            HStack(spacing: 10) {
                Picker("Filter", selection: $state.filterMode) {
                    ForEach(InstalledFilterMode.allCases) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 380)

                Spacer()

                TextField("Filter installed...", text: $state.filterText)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 210)
            }

            Divider()

            switch state.filterMode {
            case .storeManaged:
                managedManifestList
            case .allPackages:
                evaluatedPackagesList(guiOnly: false)
            case .guiOnly:
                evaluatedPackagesList(guiOnly: true)
            }
        }
        .padding(20)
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
            VStack(spacing: 10) {
                Image(systemName: "shippingbox")
                    .font(.system(size: 36))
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
                    .buttonStyle(.borderedProminent)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 18) {
                    if !viewModel.duplicates.isEmpty {
                        duplicatesBanner
                    }
                    if !filteredManifestApps.isEmpty {
                        VStack(alignment: .leading, spacing: 0) {
                            sectionHeader("Nix App Store (\(filteredManifestApps.count))")
                            ForEach(Array(filteredManifestApps.enumerated()), id: \.element.id) { index, entry in
                                manifestRow(entry)
                                if index < filteredManifestApps.count - 1 {
                                    Divider()
                                }
                            }
                        }
                    }
                    if !filteredMigratableApps.isEmpty {
                        VStack(alignment: .leading, spacing: 0) {
                            sectionHeader("Standalone Apps Available in Nix (\(filteredMigratableApps.count))")
                            ForEach(Array(filteredMigratableApps.enumerated()), id: \.element.id) { index, cand in
                                migratableRow(cand)
                                if index < filteredMigratableApps.count - 1 {
                                    Divider()
                                }
                            }
                        }
                    }
                    ForEach(filteredExternalSources, id: \.source.id) { source, result in
                        VStack(alignment: .leading, spacing: 0) {
                            sectionHeader("\(source.name) (External)")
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
                                        ForEach(Array(installedPkgs.enumerated()), id: \.element.id) { idx, pkg in
                                            HStack(spacing: 12) {
                                                Image(systemName: "terminal")
                                                    .frame(width: 28, height: 28)
                                                    .foregroundColor(.secondary)
                                                VStack(alignment: .leading, spacing: 2) {
                                                    Text(pkg.pname).font(.body.weight(.medium))
                                                    Text(pkg.currentVersion)
                                                        .font(.system(.caption, design: .monospaced))
                                                        .foregroundColor(.secondary)
                                                }
                                                Spacer()
                                                if pkg.hasUpdate {
                                                    Text("\(pkg.currentVersion) → \(pkg.availableVersion)")
                                                        .font(.system(.caption, design: .monospaced))
                                                        .foregroundColor(.accentColor)
                                                }
                                            }
                                            .padding(.vertical, 6)
                                            if idx < installedPkgs.count - 1 {
                                                Divider()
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
                }
                .padding(.vertical, 4)
            }
        }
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
            .buttonStyle(RowActionButtonStyle(variant: .destructive))
            .disabled(viewModel.isBusy)
        }
        .padding(12)
        .background(Color.orange.opacity(0.10))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color.orange.opacity(0.32), lineWidth: 1)
        )
        .cornerRadius(10)
    }

    private func migratableRow(_ candidate: StandaloneAppCandidate) -> some View {
        let isMigrating = viewModel.isBusy && viewModel.activeTargetID == candidate.id
        return HStack(spacing: 12) {
            Image(nsImage: AppIconStore.shared.bundleIcon(forPath: candidate.bundlePath))
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .frame(width: 34, height: 34)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(candidate.appName)
                        .font(.headline)
                    Text(candidate.locationLabel)
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(Color.secondary.opacity(0.14))
                        .foregroundColor(.secondary)
                        .clipShape(Capsule())
                }
                Text("nixpkgs#\(candidate.catalogAttr) · \(candidate.summary)")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            Button {
                viewModel.pendingMigrateToNix = candidate
            } label: {
                if isMigrating {
                    HStack(spacing: 5) {
                        ProgressView()
                            .controlSize(.mini)
                            .colorScheme(.dark)
                        Text("Moving...")
                    }
                } else {
                    Text("Move to Nix")
                }
            }
            .buttonStyle(RowActionButtonStyle(variant: .primary))
            .disabled(viewModel.isBusy)
        }
        .padding(.vertical, 8)
    }

    private func sectionHeader(_ title: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundColor(.secondary)
            Divider()
        }
        .padding(.bottom, 2)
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
        let isThirdParty = entry.kind == .flake || entry.kind == .githubRelease
        let rowDuplicates = viewModel.duplicates.filter { $0.manifestEntryID == entry.id }
        let primaryDuplicate = rowDuplicates.first
        let isUpdatingThis = viewModel.isBusy && (
            viewModel.activeTargetID == entry.id
            || (entry.kind == .flake && entry.inputName?.isEmpty == false && viewModel.activeTargetID == entry.inputName)
        )

        return HStack(spacing: 12) {
            if let bundle {
                Image(nsImage: AppIconStore.shared.bundleIcon(forPath: bundle))
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 34, height: 34)
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: 8)
                        .fill((isThirdParty ? Color.purple : Color.accentColor).opacity(0.14))
                    Image(systemName: entry.kind == .githubRelease ? "arrow.down.circle.fill" : (entry.kind == .flake ? "link.circle.fill" : "app.fill"))
                        .foregroundColor(isThirdParty ? .purple : .accentColor)
                }
                .frame(width: 34, height: 34)
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(entry.name)
                        .font(.headline)
                    Text(badgeLabel(for: entry.kind))
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background((isThirdParty ? Color.purple : Color.accentColor).opacity(0.14))
                        .foregroundColor(isThirdParty ? .purple : .accentColor)
                        .clipShape(Capsule())
                    if let dup = primaryDuplicate {
                        Text("Duplicate in \(dup.locationLabel)")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(Color.orange.opacity(0.16))
                            .foregroundColor(.orange)
                            .clipShape(Capsule())
                    }
                }
                HStack(spacing: 8) {
                    Text(entry.sourceSummary)
                        .font(.system(.caption, design: .monospaced))
                        .foregroundColor(.secondary)
                    if let matched, matched.hasUpdate, !matched.currentVersion.isEmpty {
                        Text("v\(matched.currentVersion) → v\(matched.availableVersion)")
                            .font(.system(.caption, design: .monospaced).weight(.semibold))
                            .foregroundColor(.accentColor)
                    } else if let ver = matched?.currentVersion, !ver.isEmpty {
                        Text("v\(ver)")
                            .font(.system(.caption, design: .monospaced))
                            .foregroundColor(.secondary)
                    } else if entry.kind == .githubRelease, let ver = entry.releaseVersion, !ver.isEmpty {
                        Text("v\(ver)")
                            .font(.system(.caption, design: .monospaced))
                            .foregroundColor(.secondary)
                    }
                }
            }

            Spacer()

            HStack(spacing: 8) {
                if let dup = primaryDuplicate {
                    Button("Trash Duplicate") {
                        viewModel.trashDuplicate(dup)
                    }
                    .buttonStyle(RowActionButtonStyle(variant: .secondary))
                    .help("Move \(dup.standalonePath) to Trash and keep the Nix App Store copy")
                    .disabled(viewModel.isBusy)
                }

                if matched?.hasUpdate == true || isUpdatingThis {
                    if entry.kind == .githubRelease {
                        updateButton(isUpdating: isUpdatingThis) {
                            viewModel.updateGithubApp(entryID: entry.id, displayName: entry.name)
                        }
                    } else if entry.kind == .flake, let inputName = entry.inputName, !inputName.isEmpty {
                        updateButton(isUpdating: isUpdatingThis) {
                            viewModel.updateSingleInput(inputName, displayName: entry.name, targetID: entry.id)
                        }
                    } else {
                        updateButton(isUpdating: isUpdatingThis) {
                            viewModel.updateSingleInput("nixpkgs", displayName: entry.name, targetID: entry.id)
                        }
                    }
                }

                if let bundle {
                    Button("Open") {
                        viewModel.openApp(at: bundle)
                    }
                    .buttonStyle(RowActionButtonStyle(variant: .secondary))
                }

                Button("Remove", role: .destructive) {
                    viewModel.pendingRemovalEntry = entry
                }
                .buttonStyle(RowActionButtonStyle(variant: .destructive))
                .disabled(viewModel.isBusy)

                if bundle != nil || primaryDuplicate != nil {
                    Menu {
                        if let dup = primaryDuplicate {
                            Button("Keep Nix Copy (Trash \(dup.locationLabel) Duplicate)") {
                                viewModel.trashDuplicate(dup)
                            }
                            Button("Keep \(dup.locationLabel) Copy (Quit Nix for \(entry.name))") {
                                viewModel.pendingKeepStandalone = dup
                            }
                            Divider()
                        }
                        if let bundle {
                            Button("Move to /Applications (Quit Nix)") {
                                viewModel.pendingMoveToApplications = MoveToApplicationsRequest(
                                    entry: entry,
                                    bundlePath: bundle
                                )
                            }
                            Button("Reveal in Finder") {
                                NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: bundle)])
                            }
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .font(.system(size: 14))
                            .foregroundColor(.secondary)
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                    .disabled(viewModel.isBusy)
                }
            }
        }
        .padding(.vertical, 8)
    }

    private func updateButton(label: String = "Update", isUpdating: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            if isUpdating {
                HStack(spacing: 5) {
                    ProgressView()
                        .controlSize(.mini)
                        .colorScheme(.dark)
                    Text("Updating...")
                }
            } else {
                Text(label)
            }
        }
        .buttonStyle(RowActionButtonStyle(variant: .primary))
        .disabled(viewModel.isBusy)
    }

    private func badgeLabel(for kind: StoreAppKind) -> String {
        switch kind {
        case .nixpkgs: return "nixpkgs"
        case .flake: return "Flake"
        case .githubRelease: return "GitHub"
        }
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
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(filtered.enumerated()), id: \.element.id) { idx, item in
                            let resolvedBundlePath: String? = {
                                if let bpath = item.appBundlePath, !bpath.isEmpty,
                                   FileManager.default.fileExists(atPath: bpath) {
                                    return bpath
                                }
                                return viewModel.bundlePath(forAttr: item.pname, name: item.pname)
                            }()
                            HStack(spacing: 12) {
                                if let bpath = resolvedBundlePath {
                                    Image(nsImage: AppIconStore.shared.bundleIcon(forPath: bpath))
                                        .resizable()
                                        .interpolation(.high)
                                        .aspectRatio(contentMode: .fit)
                                        .frame(width: 28, height: 28)
                                } else {
                                    Image(systemName: item.isGUIApp ? "app.fill" : "terminal")
                                        .frame(width: 28, height: 28)
                                        .foregroundColor(.secondary)
                                }

                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(item.pname).font(.body.weight(.medium))
                                        if item.isGUIApp {
                                            Text("App")
                                                .font(.caption2.weight(.semibold))
                                                .padding(.horizontal, 5)
                                                .padding(.vertical, 1)
                                                .background(Color.accentColor.opacity(0.14))
                                                .foregroundColor(.accentColor)
                                                .clipShape(Capsule())
                                        }
                                    }
                                    Text(item.source == "github" ? "GitHub Release" : (item.source == "system" ? "environment.systemPackages" : "home.packages"))
                                        .font(.caption2)
                                        .foregroundColor(.secondary)
                                }

                                Spacer()

                                if item.hasUpdate {
                                    Text("\(item.currentVersion) → \(item.availableVersion)")
                                        .font(.system(.caption, design: .monospaced))
                                        .foregroundColor(.accentColor)
                                } else {
                                    Text(item.currentVersion.isEmpty ? "installed" : item.currentVersion)
                                        .font(.system(.caption, design: .monospaced))
                                        .foregroundColor(.secondary)
                                }

                                if let bpath = resolvedBundlePath {
                                    Button("Open") {
                                        viewModel.openApp(at: bpath)
                                    }
                                    .buttonStyle(RowActionButtonStyle(variant: .secondary))
                                }

                                if let entryID = item.manifestEntryID,
                                   let entry = viewModel.manifest.apps.first(where: { $0.id == entryID }) {
                                    Button("Remove", role: .destructive) {
                                        viewModel.pendingRemovalEntry = entry
                                    }
                                    .buttonStyle(RowActionButtonStyle(variant: .destructive))
                                    .disabled(viewModel.isBusy)
                                }
                            }
                            .padding(.vertical, 7)
                            if idx < filtered.count - 1 {
                                Divider()
                            }
                        }
                    }
                }
            }
        } else {
            VStack(spacing: 10) {
                Text("No flake package scan cached yet.")
                    .font(.headline)
                Text("Run Check Now to evaluate all packages in \(viewModel.config.flakePath)#\(viewModel.config.hostName).")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                Button("Scan Flake Packages") {
                    viewModel.checkForUpdates()
                }
                .buttonStyle(.borderedProminent)
                .disabled(viewModel.isBusy)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

struct UpdatesView: View {
    @ObservedObject var viewModel: StoreViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center) {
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
                .disabled(viewModel.isBusy)

                if viewModel.checkResult?.hasAnyUpdate ?? true {
                    Button("Update All") {
                        viewModel.updateAll()
                    }
                    .buttonStyle(RowActionButtonStyle(variant: .primary))
                    .disabled(viewModel.isBusy)
                }
            }

            Divider()

            storeUpdateRow

            if let result = viewModel.checkResult {
                let flakeUpdates = result.updatesAvailable
                let extUpdates = result.externalUpdatesAvailable
                if !flakeUpdates.isEmpty || !extUpdates.isEmpty {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 18) {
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
                                                Image(systemName: "shippingbox.fill")
                                                    .foregroundColor(.purple)
                                                    .frame(width: 28, height: 28)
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
                                                        if isUpdating {
                                                            HStack(spacing: 5) {
                                                                ProgressView()
                                                                    .controlSize(.mini)
                                                                    .colorScheme(.dark)
                                                                Text("Updating...")
                                                            }
                                                        } else {
                                                            Text("Update")
                                                        }
                                                    }
                                                    .buttonStyle(RowActionButtonStyle(variant: .primary))
                                                    .disabled(viewModel.isBusy)
                                                }
                                            }
                                            .padding(.vertical, 6)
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
                        .padding(.vertical, 4)
                    }
                } else if result.flakeLockChanged {
                    VStack(spacing: 10) {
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
                        .buttonStyle(RowActionButtonStyle(variant: .primary))
                        .disabled(viewModel.isBusy)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    let extCount = result.externalSources.reduce(0) { $0 + $1.packages.count }
                    VStack(spacing: 10) {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.system(size: 40))
                            .foregroundColor(.green)
                        Text("All apps are up to date")
                            .font(.headline)
                        Text("Checked \(result.items.count + extCount) package(s) in \(viewModel.config.flakePath) and \(viewModel.externalSources.count) external source(s).")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            } else {
                VStack(spacing: 10) {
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
                    .buttonStyle(.borderedProminent)
                    .disabled(viewModel.isBusy)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .padding(20)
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
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color.accentColor.opacity(0.14))
                Image(systemName: "shippingbox.fill")
                    .foregroundColor(.accentColor)
            }
            .frame(width: 34, height: 34)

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
                    .buttonStyle(RowActionButtonStyle(variant: .primary))
                    .disabled(viewModel.isBusy)
                case .restart:
                    Button("Update and restart") {
                        viewModel.applyStoreUpdate()
                    }
                    .buttonStyle(RowActionButtonStyle(variant: .primary))
                    .disabled(viewModel.isBusy)
                }
            } else {
                Button("Check app") {
                    viewModel.checkStoreUpdate()
                }
                .controlSize(.small)
                .disabled(viewModel.isBusy)
            }
        }
        .padding(12)
        .background(Color(NSColor.controlBackgroundColor))
        .cornerRadius(10)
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
                    .frame(width: 32, height: 32)
            } else {
                Image(systemName: item.isGUIApp ? "app.badge" : "shippingbox.fill")
                    .foregroundColor(.accentColor)
                    .frame(width: 32, height: 32)
            }

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(item.pname).font(.headline)
                    if item.isGUIApp {
                        Text("App")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Color.accentColor.opacity(0.14))
                            .foregroundColor(.accentColor)
                            .clipShape(Capsule())
                    }
                }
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
                .buttonStyle(RowActionButtonStyle(variant: .primary))
                .disabled(viewModel.isBusy)
            } else if let inputName = item.flakeInputName, !inputName.isEmpty, inputName != "nixpkgs" {
                Button {
                    viewModel.updateSingleInput(inputName, displayName: item.pname, targetID: targetKey)
                } label: {
                    updateRowLabel("Update", isUpdating: isUpdatingThis)
                }
                .buttonStyle(RowActionButtonStyle(variant: .primary))
                .disabled(viewModel.isBusy)
            } else {
                Button {
                    viewModel.updateSingleInput("nixpkgs", displayName: "nixpkgs apps", targetID: targetKey)
                } label: {
                    updateRowLabel("Update nixpkgs", isUpdating: isUpdatingThis)
                }
                .buttonStyle(RowActionButtonStyle(variant: .primary))
                .disabled(viewModel.isBusy)
            }
        }
        .padding(.vertical, 8)
    }

    @ViewBuilder
    private func updateRowLabel(_ title: String, isUpdating: Bool) -> some View {
        if isUpdating {
            HStack(spacing: 5) {
                ProgressView()
                    .controlSize(.mini)
                    .colorScheme(.dark)
                Text("Updating...")
            }
        } else {
            Text(title)
        }
    }
}
