import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @ObservedObject var viewModel: StoreViewModel
    @State private var isDropTargeted = false

    var body: some View {
        detailView
            .frame(minWidth: 720, minHeight: 560)
            .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
            .overlay(alignment: .bottom) {
                FloatingActivityPill(viewModel: viewModel)
            }
            .overlay {
                if isDropTargeted {
                    dmgDropOverlay
                        .transition(.opacity)
                }
            }
            .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
                handleFileDrop(providers: providers)
            }
            .animation(.easeOut(duration: 0.16), value: isDropTargeted)
            .modifier(StoreSheetsAndAlertsModifier(viewModel: viewModel))
            .modifier(StoreSystemDialogsModifier(viewModel: viewModel))
            .modifier(StoreAppActionDialogsModifier(viewModel: viewModel))
    }

    @ViewBuilder
    private var detailView: some View {
        if viewModel.isShowingSettings {
            SettingsView(viewModel: viewModel)
                .modifier(StoreToolbarModifier(updateCount: 0, viewModel: viewModel))
        } else {
            AppsView(viewModel: viewModel)
        }
    }

    private var dmgDropOverlay: some View {
        ZStack {
            Color.black.opacity(0.22)
                .ignoresSafeArea()
            VStack(spacing: 12) {
                Image(systemName: "externaldrive.badge.plus")
                    .font(.system(size: 40, weight: .medium))
                    .foregroundColor(.accentColor)
                Text("Drop .dmg to Install with Nix")
                    .font(.title3.bold())
                Text("Nix App Store will inspect the disk image and choose the cleanest declarative install.")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 320)
            }
            .padding(28)
            .liquidGlassSurface(cornerRadius: 24, tint: .accentColor)
        }
        .allowsHitTesting(false)
    }

    private func handleFileDrop(providers: [NSItemProvider]) -> Bool {
        var handled = false
        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            handled = true
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                let resolvedURL: URL?
                if let data = item as? Data {
                    resolvedURL = URL(dataRepresentation: data, relativeTo: nil)
                } else if let url = item as? URL {
                    resolvedURL = url
                } else if let str = item as? String {
                    resolvedURL = URL(string: str)
                } else {
                    resolvedURL = nil
                }
                guard let url = resolvedURL, url.isFileURL, url.pathExtension.lowercased() == "dmg" else { return }
                Task { @MainActor in
                    viewModel.handleIncomingDmgFile(url)
                }
            }
        }
        return handled
    }
}

struct StoreToolbarModifier: ViewModifier {
    let updateCount: Int
    @ObservedObject var viewModel: StoreViewModel

    func body(content: Content) -> some View {
        content.toolbar {
            if viewModel.isShowingSettings {
                ToolbarItem(placement: .navigation) {
                    Button {
                        viewModel.closeSettings()
                    } label: {
                        Label("Apps", systemImage: "chevron.left")
                    }
                    .help("Back to Apps")
                }

                ToolbarItemGroup(placement: .primaryAction) {
                    Button {
                        viewModel.refreshLocalState()
                    } label: {
                        Label("Re-check", systemImage: "arrow.clockwise")
                    }
                    .help("Re-check environment and .dmg handler status")
                }
            } else {
                ToolbarItemGroup(placement: .primaryAction) {
                    Button {
                        viewModel.checkForUpdates()
                    } label: {
                        let isChecking = viewModel.isActive(targetKey: "check-updates")
                        Label(
                            isChecking ? "Checking…" : "Check Updates",
                            systemImage: "arrow.triangle.2.circlepath"
                        )
                    }
                    .disabled(viewModel.isActive(targetKey: "check-updates") || viewModel.isQueued(targetKey: "check-updates"))
                    .help(viewModel.lastCheckedTooltip)

                    if updateCount > 1 {
                        Button {
                            viewModel.updateAll()
                        } label: {
                            Label(
                                "Update All (\(updateCount))",
                                systemImage: "arrow.down.circle.fill"
                            )
                        }
                        .tint(.accentColor)
                        .disabled(viewModel.isActive(targetKey: "update-all") || viewModel.isQueued(targetKey: "update-all"))
                    }

                    Button {
                        viewModel.refreshLocalState()
                    } label: {
                        Label("Refresh", systemImage: "arrow.clockwise")
                    }
                    .help("Refresh installed apps")
                }
            }

            if viewModel.showSetupWarningButton {
                ToolbarSpacer(.fixed, placement: .primaryAction)

                ToolbarItem(placement: .primaryAction) {
                    Button {
                        viewModel.openSetupChecklist()
                    } label: {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(Color.orange)
                    }
                    .accessibilityLabel("Setup Checklist")
                    .help(viewModel.setupChecklistTooltip)
                }
            }

            ToolbarSpacer(.flexible, placement: .primaryAction)

            if !viewModel.isShowingSettings {
                ToolbarItem(placement: .primaryAction) {
                    UnifiedInputToolbarField(viewModel: viewModel)
                }
                .sharedBackgroundVisibility(.hidden)

                ToolbarSpacer(.flexible, placement: .primaryAction)
            }

            ToolbarItem(placement: .primaryAction) {
                Button {
                    viewModel.toggleSettings()
                } label: {
                    Image(systemName: viewModel.isShowingSettings ? "gearshape.fill" : "gearshape")
                        .foregroundStyle(viewModel.isShowingSettings ? Color.accentColor : Color.primary)
                }
                .accessibilityLabel("Settings")
                .help(viewModel.isShowingSettings ? "Close Settings" : "Settings (⌘,)")
            }
        }
    }
}

private struct StoreSheetsAndAlertsModifier: ViewModifier {
    @ObservedObject var viewModel: StoreViewModel

    func body(content: Content) -> some View {
        content
            .sheet(item: $viewModel.pendingInstallRequest) { request in
                InstallConfirmationSheet(
                    request: request,
                    onConfirm: { viewModel.confirmInstall(request) },
                    onCancel: { viewModel.pendingInstallRequest = nil }
                )
            }
            .sheet(item: $viewModel.pendingDmgInspection) { inspection in
                DmgInstallSheet(
                    inspection: inspection,
                    onInstall: { strategy in
                        viewModel.installFromDmg(inspection, strategy: strategy)
                    },
                    onOpenDiskImageMounter: {
                        viewModel.openDmgInDiskImageMounter(inspection)
                    },
                    onCancel: {
                        viewModel.pendingDmgInspection = nil
                    }
                )
            }
            .sheet(isPresented: $viewModel.showExternalSourceSheet) {
                ExternalSourceSheet(viewModel: viewModel)
            }
            .alert(
                "Handle .dmg Files with Nix App Store?",
                isPresented: $viewModel.showFirstLaunchDmgPrompt
            ) {
                Button("Set as Default for .dmg") {
                    viewModel.acceptFirstLaunchDmgPrompt()
                }
                Button("Not Now", role: .cancel) {
                    viewModel.dismissFirstLaunchDmgPrompt()
                }
            } message: {
                Text("When you double-click a downloaded .dmg installer, Nix App Store can inspect it and install the app declaratively through Nix. You can still open non-app disk images in DiskImageMounter anytime, or change this in Settings.")
            }
            .alert(
                "Invalid Link",
                isPresented: Binding(
                    get: { viewModel.deepLinkError != nil },
                    set: { if !$0 { viewModel.deepLinkError = nil } }
                )
            ) {
                Button("OK") { viewModel.deepLinkError = nil }
            } message: {
                Text(viewModel.deepLinkError ?? "")
            }
            .alert(
                "Could Not Open Disk Image",
                isPresented: Binding(
                    get: { viewModel.dmgError != nil },
                    set: { if !$0 { viewModel.dmgError = nil } }
                )
            ) {
                Button("OK") { viewModel.dmgError = nil }
            } message: {
                Text(viewModel.dmgError ?? "")
            }
    }
}

private struct StoreSystemDialogsModifier: ViewModifier {
    @ObservedObject var viewModel: StoreViewModel

    func body(content: Content) -> some View {
        let brewPrefix = viewModel.homebrew.prefix.isEmpty ? "/opt/homebrew" : viewModel.homebrew.prefix
        content
            .confirmationDialog(
                "Move Nix App Store to Nix?",
                isPresented: $viewModel.showMoveToNixConfirmation,
                titleVisibility: .visible
            ) {
                Button("Move to Nix") {
                    viewModel.moveSelfToNix()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Nix App Store will install its prebuilt binary via Nix (no local compiling), update your LaunchAgent if enabled, move the standalone app to Trash, and relaunch the Nix-managed copy.")
            }
            .confirmationDialog(
                "Move Homebrew to Nix?",
                isPresented: $viewModel.showAdoptHomebrewConfirmation,
                titleVisibility: .visible
            ) {
                Button("Move Homebrew to Nix") {
                    viewModel.adoptHomebrewInNix()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Captures your current Homebrew taps, formulae, and casks into apps.json and enables nix-darwin's declarative `homebrew` module in flake.nix.")
            }
            .confirmationDialog(
                "Delete Homebrew from your Mac?",
                isPresented: $viewModel.showUninstallHomebrewConfirmation,
                titleVisibility: .visible
            ) {
                Button("Delete Homebrew", role: .destructive) {
                    viewModel.uninstallHomebrew()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Runs Homebrew's official uninstaller, removes \(brewPrefix), and disables declarative Homebrew in apps.json if enabled.")
            }
    }
}

private struct StoreAppActionDialogsModifier: ViewModifier {
    @ObservedObject var viewModel: StoreViewModel

    func body(content: Content) -> some View {
        let extName = viewModel.pendingExternalSourceRemoval?.name ?? "source"
        let remName = viewModel.pendingRemovalEntry?.name ?? "app"
        let moveName = viewModel.pendingMoveToApplications?.entry.name ?? "app"
        let dupName = viewModel.pendingKeepStandalone?.appName ?? "app"
        let dupPath = viewModel.pendingKeepStandalone?.standalonePath ?? "/Applications"

        content
            .confirmationDialog(
                "Stop tracking \(extName)?",
                isPresented: Binding(
                    get: { viewModel.pendingExternalSourceRemoval != nil },
                    set: { if !$0 { viewModel.pendingExternalSourceRemoval = nil } }
                ),
                titleVisibility: .visible
            ) {
                if let source = viewModel.pendingExternalSourceRemoval {
                    Button("Remove External Source", role: .destructive) {
                        viewModel.removeExternalSource(source)
                        viewModel.pendingExternalSourceRemoval = nil
                    }
                }
                Button("Cancel", role: .cancel) {
                    viewModel.pendingExternalSourceRemoval = nil
                }
            } message: {
                Text("This only removes the tracking entry. The external Nix installation itself is not modified.")
            }
            .confirmationDialog(
                "Remove \(remName)?",
                isPresented: Binding(
                    get: { viewModel.pendingRemovalEntry != nil },
                    set: { if !$0 { viewModel.pendingRemovalEntry = nil } }
                ),
                titleVisibility: .visible
            ) {
                if let entry = viewModel.pendingRemovalEntry {
                    Button("Remove \(entry.name)", role: .destructive) {
                        viewModel.confirmRemove(entry)
                    }
                }
                Button("Cancel", role: .cancel) {
                    viewModel.pendingRemovalEntry = nil
                }
            } message: {
                Text("This removes the app from apps.json and switches your Nix configuration.")
            }
            .confirmationDialog(
                "Move \(moveName) to /Applications?",
                isPresented: Binding(
                    get: { viewModel.pendingMoveToApplications != nil },
                    set: { if !$0 { viewModel.pendingMoveToApplications = nil } }
                ),
                titleVisibility: .visible
            ) {
                if let req = viewModel.pendingMoveToApplications {
                    Button("Move to /Applications") {
                        viewModel.confirmMoveToApplications(req)
                    }
                }
                Button("Cancel", role: .cancel) {
                    viewModel.pendingMoveToApplications = nil
                }
            } message: {
                Text("Copies the app into /Applications as a normal standalone macOS app and removes it from Nix App Store.")
            }
            .confirmationDialog(
                "Keep standalone \(dupName) and quit Nix for it?",
                isPresented: Binding(
                    get: { viewModel.pendingKeepStandalone != nil },
                    set: { if !$0 { viewModel.pendingKeepStandalone = nil } }
                ),
                titleVisibility: .visible
            ) {
                if let dup = viewModel.pendingKeepStandalone {
                    Button("Keep \(dup.locationLabel) Copy") {
                        viewModel.confirmKeepStandalone(dup)
                    }
                }
                Button("Cancel", role: .cancel) {
                    viewModel.pendingKeepStandalone = nil
                }
            } message: {
                Text("Leaves \(dupPath) untouched and removes this app from Nix App Store.")
            }
    }
}
