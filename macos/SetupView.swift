import AppKit
import SwiftUI

private final class SettingsViewState: ObservableObject {
    @Published var editFlakePath: String = ""
    @Published var pathError: String?
    @Published var editIntervalHours: Int = 24

    @Published var linkTargetKind: StoreAppKind = .githubRelease
    @Published var linkGithubRepo: String = "osbyrne/nix-app-store"
    @Published var linkFlakeURL: String = "github:osbyrne/nix-app-store"
    @Published var linkPkgAttr: String = "raycast"
    @Published var linkAppName: String = "Nix App Store"
    @Published var generatedURL: String = "nix-app-store://install?github=osbyrne/nix-app-store&name=Nix%20App%20Store"
    @Published var generatedHTML: String = ""
    @Published var copiedFeedback: String?
    @Published var developerFeedback: String?
}

struct SettingsView: View {
    @ObservedObject var viewModel: StoreViewModel
    @StateObject private var state = SettingsViewState()

    var body: some View {
        ScrollViewReader { scrollProxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    Text("Settings")
                        .font(.title2.bold())

                    configurationSection
                    ExternalSourcesSection(viewModel: viewModel)
                    landingPageLinkBuilderSection
                    existingDotfilesSection
                    developerOptionsSection
                        .id("developer-logs")
                    environmentChecklistSection
                        .id("setup-checklist")
                }
                .padding(.horizontal, 24)
                .padding(.top, 10)
                .padding(.bottom, 84)
            }
            .softScrollEdgeEffects()
            .onChange(of: viewModel.scrollToLogsTrigger) { _, _ in
                withAnimation(.easeOut(duration: 0.25)) {
                    scrollProxy.scrollTo("developer-logs", anchor: .bottom)
                }
            }
            .onChange(of: viewModel.scrollToChecklistTrigger) { _, _ in
                viewModel.pendingScrollToChecklist = false
                withAnimation(.easeOut(duration: 0.25)) {
                    scrollProxy.scrollTo("setup-checklist", anchor: .top)
                }
            }
            .onAppear {
                if viewModel.pendingScrollToChecklist {
                    viewModel.pendingScrollToChecklist = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                        withAnimation(.easeOut(duration: 0.25)) {
                            scrollProxy.scrollTo("setup-checklist", anchor: .top)
                        }
                    }
                } else if viewModel.showDeveloperLogs {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                        withAnimation(.easeOut(duration: 0.25)) {
                            scrollProxy.scrollTo("developer-logs", anchor: .bottom)
                        }
                    }
                }
            }
        }
        .task {
            syncFieldsFromConfig()
            refreshGeneratedLink()
            viewModel.refreshDmgHandlerStatus()
        }
        .task(id: state.editFlakePath) {
            while !Task.isCancelled {
                state.pathError = flakePathError()
                try? await Task.sleep(for: .seconds(2))
            }
        }
        .onChange(of: viewModel.config) { _, _ in
            syncFieldsFromConfig()
        }
        .onChange(of: state.linkTargetKind) { _, _ in refreshGeneratedLink() }
        .onChange(of: state.linkGithubRepo) { _, _ in refreshGeneratedLink() }
        .onChange(of: state.linkFlakeURL) { _, _ in refreshGeneratedLink() }
        .onChange(of: state.linkPkgAttr) { _, _ in refreshGeneratedLink() }
        .onChange(of: state.linkAppName) { _, _ in refreshGeneratedLink() }
    }

    private var environmentChecklistSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Setup Checklist")
                .font(.headline)

            statusCard(
                title: "Determinate Nix",
                subtitle: viewModel.envStatus.nixInstalled
                    ? (viewModel.envStatus.nixVersion.isEmpty ? "Nix installed" : viewModel.envStatus.nixVersion)
                        + (viewModel.envStatus.isDeterminateNix ? " (Determinate Nix)" : " (Standard Nix)")
                    : "Not installed. Determinate Nix is the recommended Nix distribution for macOS.",
                isComplete: viewModel.envStatus.nixInstalled
            ) {
                if !viewModel.envStatus.nixInstalled {
                    Button("Install Determinate Nix") {
                        viewModel.installDeterminateNix()
                    }
                    .buttonStyle(TintedCapsuleButtonStyle(variant: .accent))
                    .disabled(viewModel.isActive(targetKey: "install-determinate-nix"))
                }
            }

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
                .buttonStyle(TintedCapsuleButtonStyle(variant: .accent))
                .disabled(!viewModel.envStatus.nixInstalled || viewModel.isActive(targetKey: "bootstrap-nix-darwin"))
            }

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
                        .buttonStyle(TintedCapsuleButtonStyle(variant: .accent))
                    }
                    Button("Reveal in Finder") {
                        let url = viewModel.config.flakeDirectoryURL
                        if FileManager.default.fileExists(atPath: url.path) {
                            NSWorkspace.shared.activateFileViewerSelecting([url])
                        }
                    }
                    .buttonStyle(TintedCapsuleButtonStyle(variant: .neutral))
                    .disabled(!FileManager.default.fileExists(atPath: viewModel.config.flakeDirectoryURL.path))
                }
            }

            statusCard(
                title: "Default .dmg Handler",
                subtitle: dmgHandlerSubtitle,
                isComplete: viewModel.isDefaultDmgHandler
            ) {
                if viewModel.isDefaultDmgHandler {
                    Button("Restore DiskImageMounter") {
                        viewModel.restoreDiskImageMounter()
                    }
                    .buttonStyle(TintedCapsuleButtonStyle(variant: .neutral))
                } else {
                    Button("Set as Default for .dmg") {
                        viewModel.setAsDefaultDmgHandler()
                    }
                    .buttonStyle(TintedCapsuleButtonStyle(variant: .accent))
                    .disabled(!DmgDefaultHandler.isBundledApp)
                }
            }

            if viewModel.homebrew.installed {
                statusCard(
                    title: "Homebrew",
                    subtitle: homebrewSettingsSubtitle,
                    isComplete: viewModel.homebrew.managedByNix
                ) {
                    if viewModel.homebrew.packages.isEmpty {
                        Button("Delete Homebrew") {
                            viewModel.showUninstallHomebrewConfirmation = true
                        }
                        .buttonStyle(TintedCapsuleButtonStyle(variant: .destructive))
                        .disabled(viewModel.isActive(targetKey: "uninstall-homebrew"))
                    } else if !viewModel.homebrew.managedByNix {
                        Button("Move Homebrew to Nix") {
                            viewModel.showAdoptHomebrewConfirmation = true
                        }
                        .buttonStyle(TintedCapsuleButtonStyle(variant: .accent))
                        .disabled(viewModel.isActive(targetKey: "adopt-homebrew"))
                    }
                }
            }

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
                    .buttonStyle(TintedCapsuleButtonStyle(variant: .neutral))
                    Button(viewModel.envStatus.launchAgentInstalled ? "Disable" : "Enable Daily Checks") {
                        viewModel.toggleLaunchAgent(enabled: !viewModel.envStatus.launchAgentInstalled)
                    }
                    .buttonStyle(TintedCapsuleButtonStyle(variant: viewModel.envStatus.launchAgentInstalled ? .neutral : .accent))
                }
            }

            statusCard(
                title: "Nix App Store Installation",
                subtitle: selfInstallSubtitle,
                isComplete: viewModel.isNixManagedSelf
            ) {
                HStack(spacing: 8) {
                    if viewModel.hasSelfStoreUpdate, let action = viewModel.storeUpdate.action {
                        let label: String = {
                            switch action {
                            case .restart: return "Update & Restart"
                            case .updateInput: return "Update Store"
                            }
                        }()
                        Button(label) {
                            viewModel.applyStoreUpdate()
                        }
                        .buttonStyle(TintedCapsuleButtonStyle(variant: .accent))
                    } else {
                        let isCheckingSelf = viewModel.storeUpdate.channel == "nix"
                            ? (viewModel.isActive(targetKey: "check-updates") || viewModel.isQueued(targetKey: "check-updates"))
                            : viewModel.storeUpdate.checking
                        Button(isCheckingSelf ? "Checking…" : "Check Update") {
                            if viewModel.storeUpdate.channel == "nix" {
                                viewModel.checkForUpdates()
                            } else {
                                viewModel.checkStoreUpdate()
                            }
                        }
                        .buttonStyle(TintedCapsuleButtonStyle(variant: .neutral))
                        .disabled(isCheckingSelf)
                    }

                    if !viewModel.isNixManagedSelf && !viewModel.selfBundlePath.isEmpty && viewModel.envStatus.nixInstalled {
                        Button("Move to Nix") {
                            viewModel.showMoveToNixConfirmation = true
                        }
                        .buttonStyle(TintedCapsuleButtonStyle(variant: .accent))
                        .disabled(viewModel.isBusy)
                    }
                }
            }
        }
    }

    private var homebrewSettingsSubtitle: String {
        let count = viewModel.homebrew.packages.count
        let prefix = viewModel.homebrew.prefix.isEmpty ? "/opt/homebrew" : viewModel.homebrew.prefix
        if count == 0 {
            return "All Homebrew packages moved to Nix. You can safely delete Homebrew from \(prefix)."
        }
        if viewModel.homebrew.managedByNix {
            return "Managed declaratively via nix-darwin (\(count) package\(count == 1 ? "" : "s") remaining)."
        }
        return "Detected at \(prefix) (\(count) package\(count == 1 ? "" : "s")). Move packages to Nix or adopt Homebrew declaratively."
    }

    private var dmgHandlerSubtitle: String {
        if !DmgDefaultHandler.isBundledApp {
            return "Run Nix App Store from a .app bundle to register as the default handler for .dmg files."
        }
        if viewModel.isDefaultDmgHandler {
            return "Double-clicking a .dmg opens in Nix App Store to install declaratively (DiskImageMounter remains available per file)."
        }
        return "Currently handled by \(viewModel.currentDmgHandlerName). Set Nix App Store as default so downloaded .dmg apps are managed by Nix."
    }

    private var selfInstallSubtitle: String {
        let verNote: String = {
            if let selfNix = viewModel.selfNixUpdateItem {
                return "\(selfNix.currentVersion) → \(selfNix.availableVersion) available"
            }
            return viewModel.storeUpdate.message
        }()
        if viewModel.isNixManagedSelf {
            return "Managed by Nix (/nix/store) · \(verNote)"
        }
        if !viewModel.selfBundlePath.isEmpty {
            return "Standalone app · \(verNote). Move to Nix to manage declaratively without compiling."
        }
        return "Running outside an .app bundle · \(verNote)"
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
                    Text("Flake path")
                        .frame(width: 110, alignment: .trailing)
                    Text(verbatim: state.editFlakePath)
                        .textSelection(.enabled)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .help(state.editFlakePath)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button("Choose…") {
                        pickFlakeDirectory()
                    }
                    .buttonStyle(TintedCapsuleButtonStyle(variant: .neutral, compact: true))
                }

                if let error = state.pathError {
                    Label(error, systemImage: "exclamationmark.triangle")
                        .font(.caption)
                        .foregroundStyle(.red)
                }

                HStack {
                    Text("Check Every:")
                        .frame(width: 110, alignment: .trailing)
                    Menu {
                        Button("6 hours") { state.editIntervalHours = 6 }
                        Button("12 hours") { state.editIntervalHours = 12 }
                        Button("24 hours (Daily)") { state.editIntervalHours = 24 }
                        Button("7 days") { state.editIntervalHours = 168 }
                    } label: {
                        HStack(spacing: 6) {
                            Text(intervalLabel(state.editIntervalHours))
                                .font(.system(size: 13, weight: .semibold))
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundColor(.secondary)
                        }
                        .foregroundColor(.primary.opacity(0.9))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(Color.primary.opacity(0.07)))
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    Spacer()
                }

                HStack(spacing: 8) {
                    Spacer()
                    Button("Save settings") {
                        state.pathError = flakePathError()
                        guard state.pathError == nil else { return }
                        var updated = viewModel.config
                        updated.flakePath = state.editFlakePath
                        updated.updateCheckIntervalSeconds = state.editIntervalHours * 3600
                        viewModel.saveConfig(updated)
                    }
                    .disabled(state.pathError != nil)
                    .buttonStyle(TintedCapsuleButtonStyle(variant: .accent))
                }
            }
            .padding(16)
            .translucentSurface(cornerRadius: 14)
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

                PillSegmentedControl(
                    options: StoreAppKind.linkBuilderCases,
                    selection: $state.linkTargetKind
                ) { kind in
                    switch kind {
                    case .githubRelease: return "GitHub Release"
                    case .flake: return "Custom Flake"
                    case .nixpkgs: return "nixpkgs Package"
                    case .directDmg: return "Direct DMG"
                    }
                }

                HStack {
                    Text("App Name:")
                        .frame(width: 90, alignment: .trailing)
                    TextField("My App", text: $state.linkAppName)
                        .textFieldStyle(.roundedBorder)
                }

                if state.linkTargetKind == .githubRelease {
                    HStack {
                        Text("GitHub Repo:")
                            .frame(width: 90, alignment: .trailing)
                        TextField("owner/repo", text: $state.linkGithubRepo)
                            .textFieldStyle(.roundedBorder)
                    }
                } else if state.linkTargetKind == .flake {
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

                Text(state.generatedURL)
                    .font(.system(.caption, design: .monospaced))
                    .textSelection(.enabled)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.primary.opacity(0.05)))

                HStack(spacing: 8) {
                    Button("Copy nix-app-store:// URL") {
                        copyToPasteboard(state.generatedURL, label: "Copied URL")
                    }
                    .buttonStyle(TintedCapsuleButtonStyle(variant: .neutral))
                    Button("Copy HTML Button") {
                        copyToPasteboard(state.generatedHTML, label: "Copied HTML snippet")
                    }
                    .buttonStyle(TintedCapsuleButtonStyle(variant: .neutral))
                    Button("Test Link Now") {
                        if let url = URL(string: state.generatedURL) {
                            viewModel.handleIncomingURL(url)
                        }
                    }
                    .buttonStyle(TintedCapsuleButtonStyle(variant: .accent))

                    if let copiedFeedback = state.copiedFeedback {
                        Text(copiedFeedback)
                            .font(.caption)
                            .foregroundColor(.green)
                    }
                }
            }
            .padding(16)
            .translucentSurface(cornerRadius: 14)
        }
    }

    private var existingDotfilesSection: some View {
        DisclosureGroup("Using Nix App Store with an existing nix-darwin dotfiles flake") {
            VStack(alignment: .leading, spacing: 8) {
                Text("Already manage your Mac with your own nix-darwin flake? Import the Nix App Store darwinModule and point Flake Path above to your dotfiles directory:")
                    .font(.caption)
                    .foregroundColor(.secondary)

                Text(viewModel.dotfilesSnippet)
                    .font(.system(.caption, design: .monospaced))
                    .textSelection(.enabled)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.primary.opacity(0.05)))

                Button("Copy Module Snippet") {
                    copyToPasteboard(viewModel.dotfilesSnippet, label: "Copied Nix module snippet")
                }
                .buttonStyle(TintedCapsuleButtonStyle(variant: .neutral, compact: true))
            }
            .padding(.top, 6)
        }
        .font(.subheadline.weight(.medium))
    }

    private var developerOptionsSection: some View {
        DisclosureGroup("Developer Options & Logs", isExpanded: $viewModel.showDeveloperLogs) {
            VStack(alignment: .leading, spacing: 10) {
                Text(
                    viewModel.logs.isEmpty
                        ? "No diagnostic logs recorded in this session yet."
                        : "Diagnostic logs from this session are kept in memory for debugging (\(viewModel.logs.count) \(viewModel.logs.count == 1 ? "line" : "lines"))."
                )
                .font(.caption)
                .foregroundColor(.secondary)

                HStack(spacing: 8) {
                    Button {
                        copyLogsToPasteboard()
                    } label: {
                        Label("Copy Logs", systemImage: "doc.on.doc")
                    }
                    .buttonStyle(TintedCapsuleButtonStyle(variant: .neutral, compact: true))
                    .disabled(viewModel.logs.isEmpty)

                    Button("Clear Logs") {
                        viewModel.clearLogs()
                        showDeveloperFeedback("Cleared logs")
                    }
                    .buttonStyle(TintedCapsuleButtonStyle(variant: .neutral, compact: true))
                    .disabled(viewModel.logs.isEmpty)

                    if let feedback = state.developerFeedback {
                        Text(feedback)
                            .font(.caption)
                            .foregroundColor(.green)
                    }
                }

                if !viewModel.logs.isEmpty {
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
                        .frame(height: 180)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.primary.opacity(0.05)))
                        .onChange(of: viewModel.logs.count) { _, count in
                            if count > 0 {
                                proxy.scrollTo(count - 1, anchor: .bottom)
                            }
                        }
                    }
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .translucentSurface(cornerRadius: 12)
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
        .padding(14)
        .translucentSurface(cornerRadius: 14)
    }

    private func intervalLabel(_ hours: Int) -> String {
        switch hours {
        case 6: return "6 hours"
        case 12: return "12 hours"
        case 24: return "24 hours (Daily)"
        case 168: return "7 days"
        default: return "\(hours) hours"
        }
    }

    private func syncFieldsFromConfig() {
        state.editFlakePath = viewModel.config.flakePath
        state.editIntervalHours = max(1, viewModel.config.updateCheckIntervalSeconds / 3600)
    }

    private func refreshGeneratedLink() {
        let kind = state.linkTargetKind
        let target: String
        switch kind {
        case .githubRelease: target = state.linkGithubRepo
        case .flake: target = state.linkFlakeURL
        case .nixpkgs: target = state.linkPkgAttr
        case .directDmg: target = ""
        }
        let name = state.linkAppName
        Task {
            if let built = await viewModel.buildInstallLink(kind: kind, target: target, name: name) {
                state.generatedURL = built.url
                state.generatedHTML = built.html
            }
        }
    }

    private func flakePathError() -> String? {
        let path = state.editFlakePath
        guard !path.isEmpty else { return nil }
        let files = FileManager.default
        var directory: ObjCBool = false
        guard files.fileExists(atPath: path, isDirectory: &directory), directory.boolValue else {
            return "This folder is unavailable. Choose a folder containing flake.nix."
        }
        let flake = URL(fileURLWithPath: path).appendingPathComponent("flake.nix")
        guard (try? flake.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true,
              files.isReadableFile(atPath: flake.path) else {
            return "Choose a folder containing a readable flake.nix."
        }
        return nil
    }

    private func pickFlakeDirectory() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = false
        panel.message = "Choose a folder containing flake.nix."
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

    private func copyLogsToPasteboard() {
        let text = viewModel.formattedLogs
        guard !text.isEmpty else { return }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
        showDeveloperFeedback("Copied logs")
    }

    private func showDeveloperFeedback(_ label: String) {
        state.developerFeedback = label
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
            if state.developerFeedback == label {
                state.developerFeedback = nil
            }
        }
    }
}
