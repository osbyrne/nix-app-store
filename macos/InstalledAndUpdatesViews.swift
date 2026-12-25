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

    @ViewBuilder
    private var managedManifestList: some View {
        let hasContent = !filteredManifestApps.isEmpty || !filteredExternalSources.isEmpty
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
            List {
                if !filteredManifestApps.isEmpty {
                    Section("Nix App Store (\(filteredManifestApps.count))") {
                        ForEach(filteredManifestApps) { entry in
                            manifestRow(entry)
                        }
                    }
                }
                ForEach(filteredExternalSources, id: \.source.id) { source, result in
                    Section("\(source.name) (External)") {
                        if let result {
                            if let err = result.errorMessage, !err.isEmpty {
                                Label(err, systemImage: "exclamationmark.triangle.fill")
                                    .font(.caption)
                                    .foregroundColor(.red)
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
                                } else {
                                    ForEach(installedPkgs) { pkg in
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
                                        .padding(.vertical, 2)
                                    }
                                }
                            }
                        } else {
                            Text("Run Check Now in Updates to scan this external source.")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                }
            }
            .listStyle(.inset)
        }
    }

    private func manifestRow(_ entry: StoreAppEntry) -> some View {
        let lookupAttr = entry.kind == .nixpkgs ? (entry.attr ?? entry.name) : entry.effectivePackageKey
        let bundle = viewModel.bundlePath(forAttr: lookupAttr, name: entry.name)
        let matched = viewModel.checkResult?.items.first { $0.manifestEntryID == entry.id }
        let isThirdParty = entry.kind == .flake || entry.kind == .githubRelease

        return HStack(spacing: 12) {
            if let bundle {
                Image(nsImage: NSWorkspace.shared.icon(forFile: bundle))
                    .resizable()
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
                }
                HStack(spacing: 8) {
                    Text(entry.sourceSummary)
                        .font(.system(.caption, design: .monospaced))
                        .foregroundColor(.secondary)
                    if let ver = matched?.currentVersion, !ver.isEmpty {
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

            if entry.kind == .githubRelease {
                Button("Update") {
                    viewModel.updateGithubApp(entryID: entry.id, displayName: entry.name)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(viewModel.isBusy)
            } else if let matched, matched.hasUpdate {
                let targetInput = (entry.kind == .flake && entry.inputName?.isEmpty == false)
                    ? entry.inputName!
                    : "nixpkgs"
                Button("Update") {
                    viewModel.updateSingleInput(targetInput, displayName: entry.name)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .disabled(viewModel.isBusy)
            } else if entry.kind == .flake, let inputName = entry.inputName, !inputName.isEmpty {
                Button("Update") {
                    viewModel.updateSingleInput(inputName, displayName: entry.name)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(viewModel.isBusy)
            }

            if let bundle {
                Button("Open") {
                    viewModel.openApp(at: bundle)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }

            Button("Remove", role: .destructive) {
                viewModel.pendingRemovalEntry = entry
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .disabled(viewModel.isBusy)
        }
        .padding(.vertical, 4)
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
                List(filtered) { item in
                    HStack(spacing: 12) {
                        if let bpath = item.appBundlePath, !bpath.isEmpty {
                            Image(nsImage: NSWorkspace.shared.icon(forFile: bpath))
                                .resizable()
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

                        if let bpath = item.appBundlePath, !bpath.isEmpty {
                            Button("Open") {
                                viewModel.openApp(at: bpath)
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }

                        if let entryID = item.manifestEntryID,
                           let entry = viewModel.manifest.apps.first(where: { $0.id == entryID }) {
                            Button("Remove", role: .destructive) {
                                viewModel.pendingRemovalEntry = entry
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .disabled(viewModel.isBusy)
                        }
                    }
                    .padding(.vertical, 2)
                }
                .listStyle(.inset)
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
                    .buttonStyle(.borderedProminent)
                    .disabled(viewModel.isBusy)
                }
            }

            Divider()

            storeUpdateRow

            if let result = viewModel.checkResult {
                let flakeUpdates = result.updatesAvailable
                let extUpdates = result.externalUpdatesAvailable
                if !flakeUpdates.isEmpty || !extUpdates.isEmpty {
                    List {
                        if !flakeUpdates.isEmpty {
                            Section("Apps & Packages (\(flakeUpdates.count))") {
                                ForEach(flakeUpdates) { item in
                                    updateItemRow(item)
                                }
                            }
                        }
                        ForEach(result.externalSources) { ext in
                            if !ext.updatesAvailable.isEmpty {
                                Section("\(ext.sourceName) (External)") {
                                    ForEach(ext.updatesAvailable) { pkg in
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
                                                Button("Update") {
                                                    viewModel.updateExternalSource(source)
                                                }
                                                .buttonStyle(.bordered)
                                                .controlSize(.small)
                                                .disabled(viewModel.isBusy)
                                            }
                                        }
                                        .padding(.vertical, 2)
                                    }
                                }
                            } else if let err = ext.errorMessage, !err.isEmpty {
                                Section("\(ext.sourceName) (External)") {
                                    Label(err, systemImage: "exclamationmark.triangle.fill")
                                        .font(.caption)
                                        .foregroundColor(.red)
                                }
                            }
                        }
                    }
                    .listStyle(.inset)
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
                        .buttonStyle(.borderedProminent)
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
        .onAppear {
            if !viewModel.storeUpdate.checked && !viewModel.storeUpdate.checking && !viewModel.isBusy {
                viewModel.checkStoreUpdate()
            }
        }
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
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .disabled(viewModel.isBusy)
                case .restart:
                    Button("Update and restart") {
                        viewModel.applyStoreUpdate()
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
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
        HStack(spacing: 12) {
            if let bpath = item.appBundlePath, !bpath.isEmpty {
                Image(nsImage: NSWorkspace.shared.icon(forFile: bpath))
                    .resizable()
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
                Button("Update") {
                    viewModel.updateGithubApp(entryID: entryID, displayName: item.pname)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(viewModel.isBusy)
            } else if let inputName = item.flakeInputName, !inputName.isEmpty, inputName != "nixpkgs" {
                Button("Update") {
                    viewModel.updateSingleInput(inputName, displayName: item.pname)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(viewModel.isBusy)
            } else {
                Button("Update nixpkgs") {
                    viewModel.updateSingleInput("nixpkgs", displayName: "nixpkgs apps")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(viewModel.isBusy)
            }
        }
        .padding(.vertical, 3)
    }
}
