import NixAppStoreCore
import SwiftUI

struct ContentView: View {
    @ObservedObject var viewModel: StoreViewModel

    var body: some View {
        VStack(spacing: 0) {
            NavigationSplitView {
                sidebarView
            } detail: {
                detailView
            }

            Divider()
            activityFooter
        }
        .frame(minWidth: 820, minHeight: 540)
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
            Text("This removes the app from apps.json and switches your nix-darwin configuration.")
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
        List(StoreSidebarTab.allCases, selection: $viewModel.selectedTab) { tab in
            HStack {
                Label(tab.rawValue, systemImage: tab.symbolName)
                Spacer()
                if tab == .updates && viewModel.updatesCount > 0 {
                    Text("\(viewModel.updatesCount)")
                        .font(.caption2.bold())
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.accentColor)
                        .foregroundColor(.white)
                        .clipShape(Capsule())
                }
                if tab == .setup && !viewModel.envStatus.isReady {
                    Image(systemName: "exclamationmark.circle.fill")
                        .foregroundColor(.orange)
                        .font(.caption)
                }
            }
            .tag(tab)
        }
        .listStyle(.sidebar)
        .navigationSplitViewColumnWidth(min: 185, ideal: 210, max: 250)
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

    private var activityFooter: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                phaseIndicator
                Spacer()
                Button {
                    viewModel.showLogs.toggle()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: viewModel.showLogs ? "chevron.down" : "chevron.up")
                        Text("Logs (\(viewModel.logs.count))")
                    }
                    .font(.caption)
                }
                .buttonStyle(.borderless)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(Color(NSColor.windowBackgroundColor))

            if viewModel.showLogs {
                Divider()
                VStack(alignment: .trailing, spacing: 4) {
                    ScrollViewReader { proxy in
                        ScrollView {
                            LazyVStack(alignment: .leading, spacing: 2) {
                                ForEach(Array(viewModel.logs.enumerated()), id: \.offset) { idx, line in
                                    Text(line)
                                        .font(.system(.caption2, design: .monospaced))
                                        .textSelection(.enabled)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .id(idx)
                                }
                            }
                            .padding(8)
                        }
                        .frame(height: 150)
                        .background(Color(NSColor.textBackgroundColor))
                        .onChange(of: viewModel.logs.count) { count in
                            if count > 0 {
                                proxy.scrollTo(count - 1, anchor: .bottom)
                            }
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var phaseIndicator: some View {
        switch viewModel.phase {
        case .idle:
            HStack(spacing: 6) {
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
                .lineLimit(1)
        }
    }

    private func busyLabel(_ text: String) -> some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.small)
            Text(text)
                .font(.caption.weight(.medium))
                .foregroundColor(.secondary)
        }
    }
}
