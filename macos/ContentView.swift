import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @ObservedObject var viewModel: StoreViewModel
    @State private var isDropTargeted = false

    var body: some View {
        NavigationSplitView {
            sidebarView
        } detail: {
            detailView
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
        }
        .frame(minWidth: 860, minHeight: 580)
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
            "Stop tracking \(viewModel.pendingExternalSourceRemoval?.name ?? "source")?",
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
            "Remove \(viewModel.pendingRemovalEntry?.name ?? "app")?",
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
            "Move \(viewModel.pendingMoveToApplications?.entry.name ?? "app") to /Applications?",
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
            "Keep standalone \(viewModel.pendingKeepStandalone?.appName ?? "app") and quit Nix for it?",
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
            Text("Leaves \(viewModel.pendingKeepStandalone?.standalonePath ?? "/Applications") untouched and removes this app from Nix App Store.")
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

    private var sidebarView: some View {
        List(StoreSidebarTab.allCases, selection: $viewModel.selectedTab) { tab in
            HStack(spacing: 9) {
                Label(tab.rawValue, systemImage: tab.symbolName)
                    .font(.system(size: 14, weight: .medium))
                Spacer()
                if tab == .apps && viewModel.updatesCount > 0 {
                    Text("\(viewModel.updatesCount)")
                        .font(.caption2.bold())
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.accentColor))
                        .foregroundColor(.white)
                }
                if tab == .settings && !viewModel.envStatus.isReady {
                    Image(systemName: "exclamationmark.circle.fill")
                        .foregroundColor(.orange)
                        .font(.caption)
                }
            }
            .padding(.vertical, 3)
            .tag(tab)
        }
        .listStyle(.sidebar)
        .navigationSplitViewColumnWidth(min: 185, ideal: 210, max: 250)
    }

    @ViewBuilder
    private var detailView: some View {
        switch viewModel.selectedTab {
        case .apps:
            AppsView(viewModel: viewModel)
        case .settings:
            SettingsView(viewModel: viewModel)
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
