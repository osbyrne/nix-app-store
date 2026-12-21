import AppKit
import NixAppStoreCore
import SwiftUI

private final class SetupViewState: ObservableObject {
    @Published var editFlakePath: String = ""
    @Published var editHostName: String = ""
    @Published var editAllowUnfree: Bool = true
    @Published var editIntervalHours: Int = 24

    @Published var linkTargetKind: StoreAppKind = .flake
    @Published var linkFlakeURL: String = "github:osbyrne/nix-app-store"
    @Published var linkPkgAttr: String = "raycast"
    @Published var linkAppName: String = "Nix App Store"
    @Published var copiedFeedback: String?
}

struct SetupView: View {
    @ObservedObject var viewModel: StoreViewModel
    @StateObject private var state = SetupViewState()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Setup & System")
                        .font(.largeTitle.bold())
                    Text("Bootstrap Determinate Nix and nix-darwin, configure notifications, and generate nix-app-store:// landing page links.")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }

                environmentChecklistSection
                configurationSection
                landingPageLinkBuilderSection
                existingDotfilesSection
            }
            .padding(20)
        }
        .onAppear {
            syncFieldsFromConfig()
        }
    }

    private var environmentChecklistSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Mac Environment")
                    .font(.headline)
                Spacer()
                Button("Re-check") {
                    viewModel.refreshLocalState()
                }
                .controlSize(.small)
            }

            // 1. Determinate Nix
            statusCard(
                title: "Determinate Nix",
                subtitle: viewModel.envStatus.nixInstalled
                    ? (viewModel.envStatus.nixVersion ?? "Nix installed")
                        + (viewModel.envStatus.isDeterminateNix ? " (Determinate Nix)" : " (Standard Nix)")
                    : "Not installed. Determinate Nix is the recommended Nix distribution for macOS.",
                isComplete: viewModel.envStatus.nixInstalled
            ) {
                if !viewModel.envStatus.nixInstalled {
                    Button("Install Determinate Nix") {
                        viewModel.installDeterminateNix()
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(viewModel.isBusy)
                }
            }

            // 2. nix-darwin
            statusCard(
                title: "nix-darwin",
                subtitle: viewModel.envStatus.darwinRebuildInstalled
                    ? "Active (/run/current-system/sw/bin/darwin-rebuild)"
                    : "Manages macOS applications (/Applications/Nix Apps) and declarative system settings.",
                isComplete: viewModel.envStatus.darwinRebuildInstalled
            ) {
                Button(viewModel.envStatus.darwinRebuildInstalled ? "Rebuild System" : "Bootstrap nix-darwin") {
                    viewModel.bootstrapNixDarwin()
                }
                .buttonStyle(.borderedProminent)
                .disabled(viewModel.isBusy || !viewModel.envStatus.nixInstalled)
            }

            // 3. Nix App Store Flake
            statusCard(
                title: "Nix App Store Flake",
                subtitle: flakeSubtitle,
                isComplete: viewModel.envStatus.flakeExists
            ) {
                HStack(spacing: 8) {
                    if !viewModel.envStatus.flakeExists {
                        Button("Initialize Flake") {
                            viewModel.initializeManagedFlakeOnly()
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(viewModel.isBusy)
                    }
                    Button("Reveal in Finder") {
                        let url = viewModel.config.flakeDirectoryURL
                        if FileManager.default.fileExists(atPath: url.path) {
                            NSWorkspace.shared.activateFileViewerSelecting([url])
                        }
                    }
                    .disabled(!FileManager.default.fileExists(atPath: viewModel.config.flakeDirectoryURL.path))
                }
            }

            // 4. Background Update Notifications
            statusCard(
                title: "Background Update Checker",
                subtitle: viewModel.envStatus.launchAgentInstalled
                    ? "Scheduled LaunchAgent active (every \(max(1, viewModel.config.updateCheckIntervalSeconds / 3600))h)."
                    : "Enable a lightweight LaunchAgent to notify you automatically when app updates are available.",
                isComplete: viewModel.envStatus.launchAgentInstalled
            ) {
                HStack(spacing: 8) {
                    Button("Test Notification") {
                        viewModel.sendTestNotification()
                    }
                    Button(viewModel.envStatus.launchAgentInstalled ? "Disable" : "Enable Daily Checks") {
                        viewModel.toggleLaunchAgent(enabled: !viewModel.envStatus.launchAgentInstalled)
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
    }

    private var flakeSubtitle: String {
        if !viewModel.envStatus.flakeExists {
            return "No flake.nix found at \(viewModel.config.flakePath)."
        }
        if viewModel.envStatus.isManagedStoreFlake {
            return "Managed Nix App Store flake at \(viewModel.config.flakePath) (\(viewModel.manifest.apps.count) apps)."
        }
        return "Custom dotfiles flake at \(viewModel.config.flakePath) (preserved untouched)."
    }

    private var configurationSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Store Configuration")
                .font(.headline)

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Flake Path:")
                        .frame(width: 110, alignment: .trailing)
                    TextField("~/.config/nix-app-store", text: $state.editFlakePath)
                        .textFieldStyle(.roundedBorder)
                    Button("Choose...") {
                        pickFlakeDirectory()
                    }
                }

                HStack {
                    Text("Host Name:")
                        .frame(width: 110, alignment: .trailing)
                    TextField("darwinConfigurations host", text: $state.editHostName)
                        .textFieldStyle(.roundedBorder)
                        .frame(maxWidth: 260)
                    Spacer()
                }

                HStack {
                    Text("Check Every:")
                        .frame(width: 110, alignment: .trailing)
                    Picker("", selection: $state.editIntervalHours) {
                        Text("6 hours").tag(6)
                        Text("12 hours").tag(12)
                        Text("24 hours (Daily)").tag(24)
                        Text("7 days").tag(168)
                    }
                    .labelsHidden()
                    .frame(width: 180)
                    Spacer()
                }

                HStack {
                    Text("")
                        .frame(width: 110)
                    Toggle("Allow unfree macOS apps (Raycast, Obsidian, VS Code, Slack, etc.)", isOn: $state.editAllowUnfree)
                }

                HStack {
                    Spacer()
                    Button("Reset to ~/.config/nix-app-store") {
                        state.editFlakePath = AppConfig.defaultStorePath
                        state.editHostName = AppConfig.defaultHostName
                    }
                    Button("Save Settings") {
                        var updated = viewModel.config
                        updated.flakePath = state.editFlakePath.trimmingCharacters(in: .whitespacesAndNewlines)
                        updated.hostName = state.editHostName.trimmingCharacters(in: .whitespacesAndNewlines)
                        updated.allowUnfree = state.editAllowUnfree
                        updated.updateCheckIntervalSeconds = state.editIntervalHours * 3600
                        viewModel.saveConfig(updated)
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
            .padding(14)
            .background(Color(NSColor.controlBackgroundColor))
            .cornerRadius(10)
        }
    }

    private var generatedInstallURL: String {
        switch state.linkTargetKind {
        case .nixpkgs:
            return URLSchemeHandler.buildNixpkgsInstallURL(
                pkg: state.linkPkgAttr.trimmingCharacters(in: .whitespacesAndNewlines),
                name: state.linkAppName.trimmingCharacters(in: .whitespacesAndNewlines)
            )
        case .flake:
            let parts = URLSchemeHandler.splitFlakeReference(state.linkFlakeURL.trimmingCharacters(in: .whitespacesAndNewlines))
            return URLSchemeHandler.buildFlakeInstallURL(
                flake: parts.flakeUrl,
                pkg: parts.outputAttr,
                name: state.linkAppName.trimmingCharacters(in: .whitespacesAndNewlines)
            )
        }
    }

    private var landingPageLinkBuilderSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("\"Download with Nix App Store\" Landing Page Link")
                .font(.headline)

            VStack(alignment: .leading, spacing: 10) {
                Text("Generate a nix-app-store:// protocol link or HTML button to embed on your app's website.")
                    .font(.caption)
                    .foregroundColor(.secondary)

                Picker("Source", selection: $state.linkTargetKind) {
                    Text("Custom Flake").tag(StoreAppKind.flake)
                    Text("nixpkgs Package").tag(StoreAppKind.nixpkgs)
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 300)

                HStack {
                    Text("App Name:")
                        .frame(width: 90, alignment: .trailing)
                    TextField("My App", text: $state.linkAppName)
                        .textFieldStyle(.roundedBorder)
                }

                if state.linkTargetKind == .flake {
                    HStack {
                        Text("Flake Ref:")
                            .frame(width: 90, alignment: .trailing)
                        TextField("github:owner/repo#package", text: $state.linkFlakeURL)
                            .textFieldStyle(.roundedBorder)
                    }
                } else {
                    HStack {
                        Text("Package:")
                            .frame(width: 90, alignment: .trailing)
                        TextField("raycast", text: $state.linkPkgAttr)
                            .textFieldStyle(.roundedBorder)
                    }
                }

                Text(generatedInstallURL)
                    .font(.system(.caption, design: .monospaced))
                    .textSelection(.enabled)
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(NSColor.textBackgroundColor))
                    .cornerRadius(6)

                HStack(spacing: 8) {
                    Button("Copy nix-app-store:// URL") {
                        copyToPasteboard(generatedInstallURL, label: "Copied URL")
                    }
                    Button("Copy HTML Button") {
                        let html = URLSchemeHandler.buildLandingPageHTMLSnippet(
                            installURL: generatedInstallURL,
                            appName: state.linkAppName.isEmpty ? "App" : state.linkAppName
                        )
                        copyToPasteboard(html, label: "Copied HTML snippet")
                    }
                    Button("Test Link Now") {
                        if let url = URL(string: generatedInstallURL) {
                            viewModel.handleIncomingURL(url)
                        }
                    }
                    .buttonStyle(.borderedProminent)

                    if let copiedFeedback = state.copiedFeedback {
                        Text(copiedFeedback)
                            .font(.caption)
                            .foregroundColor(.green)
                    }
                }
            }
            .padding(14)
            .background(Color(NSColor.controlBackgroundColor))
            .cornerRadius(10)
        }
    }

    private var existingDotfilesSection: some View {
        DisclosureGroup("Using Nix App Store with an existing nix-darwin dotfiles flake") {
            let snippet = StoreFlakeGenerator.existingDotfilesModuleSnippet(
                flakePath: viewModel.config.flakePath,
                hostName: viewModel.config.hostName
            )
            VStack(alignment: .leading, spacing: 8) {
                Text("Already manage your Mac with your own nix-darwin flake? Import the Nix App Store darwinModule and point Flake Path above to your dotfiles directory:")
                    .font(.caption)
                    .foregroundColor(.secondary)

                Text(snippet)
                    .font(.system(.caption, design: .monospaced))
                    .textSelection(.enabled)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(NSColor.textBackgroundColor))
                    .cornerRadius(6)

                Button("Copy Module Snippet") {
                    copyToPasteboard(snippet, label: "Copied Nix module snippet")
                }
                .controlSize(.small)
            }
            .padding(.top, 6)
        }
        .font(.subheadline.weight(.medium))
    }

    private func statusCard<ActionContent: View>(
        title: String,
        subtitle: String,
        isComplete: Bool,
        @ViewBuilder action: () -> ActionContent
    ) -> some View {
        HStack(spacing: 12) {
            Image(systemName: isComplete ? "checkmark.circle.fill" : "circle.dashed")
                .font(.title2)
                .foregroundColor(isComplete ? .green : .orange)
                .frame(width: 28)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.headline)
                Text(subtitle)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Spacer()

            action()
        }
        .padding(12)
        .background(Color(NSColor.controlBackgroundColor))
        .cornerRadius(10)
    }

    private func syncFieldsFromConfig() {
        state.editFlakePath = viewModel.config.flakePath
        state.editHostName = viewModel.config.hostName
        state.editAllowUnfree = viewModel.config.allowUnfree
        state.editIntervalHours = max(1, viewModel.config.updateCheckIntervalSeconds / 3600)
    }

    private func pickFlakeDirectory() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        panel.prompt = "Select Flake Directory"
        if panel.runModal() == .OK, let url = panel.url {
            state.editFlakePath = url.path
        }
    }

    private func copyToPasteboard(_ text: String, label: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
        state.copiedFeedback = label
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
            if state.copiedFeedback == label {
                state.copiedFeedback = nil
            }
        }
    }
}
