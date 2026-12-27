import SwiftUI

struct ContentView: View {
    @ObservedObject var viewModel: StoreViewModel

    var body: some View {
        NavigationSplitView {
            sidebarView
        } detail: {
            detailView
                .safeAreaInset(edge: .top, spacing: 0) {
                    if viewModel.selectedTab != .setup, viewModel.phase != .idle {
                        VStack(spacing: 0) {
                            transientActivityBanner
                            Divider()
                        }
                    }
                }
        }
        .frame(minWidth: 860, minHeight: 580)
        .sheet(item: $viewModel.pendingInstallRequest) { request in
            InstallConfirmationSheet(
                request: request,
                onConfirm: { viewModel.confirmInstall(request) },
                onCancel: { viewModel.pendingInstallRequest = nil }
            )
        }
        .sheet(isPresented: $viewModel.showCustomFlakeSheet) {
            CustomFlakeInstallSheet(viewModel: viewModel)
        }
        .sheet(isPresented: $viewModel.showExternalSourceSheet) {
            ExternalSourceSheet(viewModel: viewModel)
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
        .confirmationDialog(
            "Move \(viewModel.pendingMigrateToNix?.appName ?? "app") to Nix App Store?",
            isPresented: Binding(
                get: { viewModel.pendingMigrateToNix != nil },
                set: { if !$0 { viewModel.pendingMigrateToNix = nil } }
            ),
            titleVisibility: .visible
        ) {
            if let cand = viewModel.pendingMigrateToNix {
                Button("Move to Nix App Store") {
                    viewModel.confirmMigrateStandaloneToNix(cand)
                }
            }
            Button("Cancel", role: .cancel) {
                viewModel.pendingMigrateToNix = nil
            }
        } message: {
            Text("Installs nixpkgs#\(viewModel.pendingMigrateToNix?.catalogAttr ?? "") declaratively via Nix App Store, then moves \(viewModel.pendingMigrateToNix?.bundlePath ?? "") to Trash.")
        }
        .alert(
            "Invalid nix-app-store:// Link",
            isPresented: Binding(
                get: { viewModel.deepLinkError != nil },
                set: { if !$0 { viewModel.deepLinkError = nil } }
            )
        ) {
            Button("OK") { viewModel.deepLinkError = nil }
        } message: {
            Text(viewModel.deepLinkError ?? "")
        }
    }

    private var sidebarView: some View {
        List(selection: $viewModel.selectedTab) {
            Section {
                ForEach(StoreSidebarTab.allCases) { tab in
                    HStack(spacing: 10) {
                        Image(systemName: tab.symbolName)
                            .font(.system(size: 16, weight: .medium))
                            .frame(width: 22, alignment: .center)
                            .foregroundColor(viewModel.selectedTab == tab ? .white : .accentColor)
                        Text(tab.rawValue)
                            .font(.system(size: 14.5, weight: viewModel.selectedTab == tab ? .semibold : .medium))
                        Spacer()
                        if tab == .updates && viewModel.updatesCount > 0 {
                            Text("\(viewModel.updatesCount)")
                                .font(.caption2.bold())
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(viewModel.selectedTab == tab ? Color.white.opacity(0.24) : Color.accentColor)
                                .foregroundColor(.white)
                                .clipShape(Capsule())
                        }
                        if tab == .setup && !viewModel.envStatus.isReady {
                            Image(systemName: "exclamationmark.circle.fill")
                                .foregroundColor(viewModel.selectedTab == tab ? .white : .orange)
                                .font(.caption)
                        }
                    }
                    .padding(.vertical, 5)
                    .padding(.horizontal, 4)
                    .tag(tab)
                }
            } header: {
                Divider()
                    .padding(.bottom, 6)
            }
        }
        .listStyle(.sidebar)
        .environment(\.defaultMinListRowHeight, 38)
        .searchable(text: $viewModel.searchQuery, placement: .sidebar, prompt: "Search")
        .onSubmit(of: .search) {
            if !viewModel.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                viewModel.selectedTab = .discover
                viewModel.searchNixpkgsNow()
            }
        }
        .onChange(of: viewModel.searchQuery) { _, newValue in
            let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                viewModel.liveSearchResults = []
                viewModel.searchError = nil
            } else if viewModel.selectedTab != .discover {
                viewModel.selectedTab = .discover
            }
        }
        .navigationSplitViewColumnWidth(min: 205, ideal: 228, max: 265)
    }

    @ViewBuilder
    private var detailView: some View {
        switch viewModel.selectedTab {
        case .discover:
            DiscoverView(viewModel: viewModel)
        case .installed:
            InstalledView(viewModel: viewModel)
        case .updates:
            UpdatesView(viewModel: viewModel)
        case .setup:
            SetupView(viewModel: viewModel)
        }
    }

    private var transientActivityBanner: some View {
        HStack(spacing: 10) {
            PhaseStatusView(viewModel: viewModel)
            Spacer()
            if !viewModel.isBusy {
                Button("Dismiss") {
                    viewModel.dismissPhase()
                }
                .buttonStyle(.borderless)
                .font(.caption)
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 10)
        .background(.bar)
    }
}

struct PhaseStatusView: View {
    @ObservedObject var viewModel: StoreViewModel

    var body: some View {
        switch viewModel.phase {
        case .idle:
            HStack(spacing: 7) {
                Circle()
                    .fill(viewModel.envStatus.isReady ? Color.green : Color.orange)
                    .frame(width: 8, height: 8)
                Text(viewModel.envStatus.isReady
                     ? "Ready (\(viewModel.config.flakePath)#\(viewModel.config.hostName))"
                     : "Setup required")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        case .checking:
            busyLabel("Checking for updates...")
        case .installing(let name):
            busyLabel("Installing \(name)...")
        case .removing(let name):
            busyLabel("Removing \(name)...")
        case .updating(let target):
            busyLabel("Updating \(target)...")
        case .bootstrapping(let tool):
            busyLabel("Setting up \(tool)...")
        case .succeeded(let message):
            Label(message, systemImage: "checkmark.circle.fill")
                .font(.caption.weight(.medium))
                .foregroundColor(.green)
        case .failed(let message):
            Label(message, systemImage: "exclamationmark.triangle.fill")
                .font(.caption.weight(.medium))
                .foregroundColor(.red)
                .lineLimit(2)
        }
    }

    private func busyLabel(_ text: String) -> some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.small)
            VStack(alignment: .leading, spacing: 1) {
                Text(text)
                    .font(.caption.weight(.medium))
                    .foregroundColor(.primary)
                if !viewModel.latestLogLine.isEmpty && viewModel.latestLogLine != text {
                    Text(viewModel.latestLogLine)
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
        }
    }
}
