import AppKit
import NixAppStoreCore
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
                    Text("Manage, launch, update, or remove apps in your nix-darwin system.")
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
                    .frame(width: 200)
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

    @ViewBuilder
    private var managedManifestList: some View {
        if filteredManifestApps.isEmpty {
            VStack(spacing: 10) {
                Image(systemName: "shippingbox")
                    .font(.system(size: 36))
                    .foregroundColor(.secondary)
                Text(viewModel.manifest.apps.isEmpty ? "No apps installed via Nix App Store yet" : "No matching apps")
                    .font(.headline)
                Text("Browse Discover or click a nix-app-store:// link on an app's landing page to install apps declaratively.")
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
            List(filteredManifestApps) { entry in
                let bundlePath = entry.kind == .nixpkgs
                    ? viewModel.bundlePath(forAttr: entry.attr ?? entry.name, name: entry.name)
                    : viewModel.bundlePath(forAttr: entry.effectivePackageKey, name: entry.name)
                let matchingUpdate = viewModel.checkResult?.items.first(where: { $0.manifestEntryID == entry.id })

                HStack(spacing: 12) {
                    appIcon(bundlePath: bundlePath, symbol: entry.kind == .flake ? "link.circle.fill" : "app.fill")
                        .frame(width: 36, height: 36)

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(entry.name)
                                .font(.headline)
                            Text(entry.kind == .flake ? "Flake" : "nixpkgs")
                                .font(.caption2.weight(.medium))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(
                                    (entry.kind == .flake ? Color.purple : Color.accentColor).opacity(0.15)
                                )
                                .foregroundColor(entry.kind == .flake ? .purple : .accentColor)
                                .cornerRadius(4)
                        }

                        HStack(spacing: 8) {
                            Text(entry.sourceSummary)
                                .font(.system(.caption, design: .monospaced))
                                .foregroundColor(.secondary)
                            if let item = matchingUpdate, !item.currentVersion.isEmpty {
                                Text("v\(item.currentVersion)")
                                    .font(.system(.caption2, design: .monospaced))
                                    .foregroundColor(.secondary)
                            }
                        }
                    }

                    Spacer()

                    if let item = matchingUpdate, item.hasUpdate {
                        Button("Update") {
                            let targetInput = entry.kind == .flake ? (entry.inputName ?? "nixpkgs") : "nixpkgs"
                            viewModel.updateSingleInput(targetInput, displayName: entry.name)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                        .disabled(viewModel.isBusy)
                    } else if entry.kind == .flake, let inputName = entry.inputName {
                        Button("Update") {
                            viewModel.updateSingleInput(inputName, displayName: entry.name)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .disabled(viewModel.isBusy)
                    }

                    if let path = bundlePath {
                        Button("Open") {
                            viewModel.openApp(at: path)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }

                    Button(role: .destructive) {
                        viewModel.pendingRemovalEntry = entry
                    } label: {
                        Image(systemName: "trash")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(viewModel.isBusy)
                    .help("Remove \(entry.name)")
                }
                .padding(.vertical, 4)
            }
            .listStyle(.inset)
        }
    }

    @ViewBuilder
    private func evaluatedPackagesList(guiOnly: Bool) -> some View {
        if let result = viewModel.checkResult {
            let query = state.filterText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let base = guiOnly ? result.guiApps : result.items
            let filtered = query.isEmpty ? base : base.filter { $0.pname.lowercased().contains(query) }

            if filtered.isEmpty {
                VStack(spacing: 8) {
                    Text(guiOnly ? "No GUI .app bundles detected in flake." : "No packages matched.")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(filtered) { item in
                    HStack(spacing: 12) {
                        appIcon(bundlePath: item.appBundlePath, symbol: item.isGUIApp ? "app.fill" : "terminal")
                            .frame(width: 30, height: 30)

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(item.pname)
                                    .font(.body.weight(.medium))
                                if item.isGUIApp {
                                    Text("App")
                                        .font(.caption2)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1)
                                        .background(Color.accentColor.opacity(0.15))
                                        .cornerRadius(4)
                                }
                            }
                            Text(item.source == "system" ? "environment.systemPackages" : "home.packages")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }

                        Spacer()

                        if item.hasUpdate {
                            Text("\(item.currentVersion) -> \(item.availableVersion)")
                                .font(.system(.caption, design: .monospaced))
                                .foregroundColor(.accentColor)
                        } else {
                            Text(item.currentVersion.isEmpty ? "installed" : item.currentVersion)
                                .font(.system(.caption, design: .monospaced))
                                .foregroundColor(.secondary)
                        }

                        if let path = item.appBundlePath {
                            Button("Open") {
                                viewModel.openApp(at: path)
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }

                        if let entryID = item.manifestEntryID,
                           let entry = viewModel.manifest.apps.first(where: { $0.id == entryID }) {
                            Button(role: .destructive) {
                                viewModel.pendingRemovalEntry = entry
                            } label: {
                                Image(systemName: "trash")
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

    @ViewBuilder
    private func appIcon(bundlePath: String?, symbol: String) -> some View {
        if let bundlePath {
            Image(nsImage: NSWorkspace.shared.icon(forFile: bundlePath))
                .resizable()
                .aspectRatio(contentMode: .fit)
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color.accentColor.opacity(0.12))
                Image(systemName: symbol)
                    .foregroundColor(.accentColor)
            }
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
                    Text(lastCheckedText)
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
                Spacer()
                Button("Check Now") {
                    viewModel.checkForUpdates()
                }
                .disabled(viewModel.isBusy)

                Button("Update All") {
                    viewModel.updateAll()
                }
                .buttonStyle(.borderedProminent)
                .disabled(viewModel.isBusy || !(viewModel.checkResult?.hasAnyUpdate ?? true))
            }

            Divider()

            HStack(spacing: 12) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 34, height: 34)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Nix App Store").font(.headline)
                    Text(viewModel.storeMessage)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(3)
                        .help(viewModel.storeMessage)
                }
                Spacer()
                if viewModel.checkingStore {
                    ProgressView().controlSize(.small)
                } else if viewModel.storeUpdate?.action != nil {
                    Button(viewModel.storeUpdate?.channel == .nix ? "Update via Nix" : "Update and restart") {
                        viewModel.applyStoreUpdate()
                    }
                    .disabled(viewModel.isBusy)
                } else {
                    Button("Check app") { viewModel.checkStoreUpdate() }
                        .disabled(viewModel.isBusy)
                }
            }
            .onAppear {
                if viewModel.storeUpdate == nil { viewModel.checkStoreUpdate() }
            }
            Divider()

            if let result = viewModel.checkResult {
                if !result.updatesAvailable.isEmpty {
                    List(result.updatesAvailable) { item in
                        HStack(spacing: 12) {
                            if let path = item.appBundlePath {
                                Image(nsImage: NSWorkspace.shared.icon(forFile: path))
                                    .resizable()
                                    .aspectRatio(contentMode: .fit)
                                    .frame(width: 34, height: 34)
                            } else {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 8)
                                        .fill(Color.accentColor.opacity(0.14))
                                    Image(systemName: item.isGUIApp ? "app.badge" : "shippingbox.fill")
                                        .foregroundColor(.accentColor)
                                }
                                .frame(width: 34, height: 34)
                            }

                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text(item.pname)
                                        .font(.headline)
                                    if item.isGUIApp {
                                        Text("App")
                                            .font(.caption2)
                                            .padding(.horizontal, 5)
                                            .padding(.vertical, 1)
                                            .background(Color.accentColor.opacity(0.15))
                                            .cornerRadius(4)
                                    }
                                }
                                Text("\(item.currentVersion) -> \(item.availableVersion)")
                                    .font(.system(.caption, design: .monospaced))
                                    .foregroundColor(.accentColor)
                            }

                            Spacer()

                            if let input = item.flakeInputName, input != "nixpkgs" {
                                Button("Update") {
                                    viewModel.updateSingleInput(input, displayName: item.pname)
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
                        .padding(.vertical, 4)
                    }
                    .listStyle(.inset)
                } else if result.flakeLockChanged {
                    VStack(spacing: 10) {
                        Image(systemName: "arrow.triangle.2.circlepath.circle.fill")
                            .font(.system(size: 40))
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
                    VStack(spacing: 10) {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.system(size: 44))
                            .foregroundColor(.green)
                        Text("All apps are up to date")
                            .font(.headline)
                        Text("Checked \(result.items.count) package(s) in \(viewModel.config.flakePath)#\(viewModel.config.hostName).")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            } else {
                VStack(spacing: 10) {
                    Image(systemName: "arrow.down.circle")
                        .font(.system(size: 42))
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
    }

    private var lastCheckedText: String {
        guard let date = viewModel.checkResult?.checkedAt else {
            return "Not checked yet"
        }
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .full
        return "Last checked \(formatter.localizedString(for: date, relativeTo: Date()))"
    }
}
