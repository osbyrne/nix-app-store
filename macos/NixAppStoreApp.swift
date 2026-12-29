import AppKit
import SwiftUI
import UniformTypeIdentifiers

extension Notification.Name {
    static let focusUnifiedInput = Notification.Name("dev.osbyrne.nix-app-store.focusUnifiedInput")
}

@main
struct NixAppStoreApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @StateObject private var viewModel = StoreViewModel()

    init() {
        NSWindow.allowsAutomaticWindowTabbing = false
    }

    var body: some Scene {
        Window("Nix App Store", id: "store") {
            ContentView(viewModel: viewModel)
                .onAppear {
                    appDelegate.bind(viewModel: viewModel)
                }
        }
        #if WEBSITE_CAPTURE
        .defaultLaunchBehavior(.presented)
        #endif
        .windowStyle(.titleBar)
        .windowToolbarStyle(.unified(showsTitle: false))
        .defaultSize(width: 980, height: 680)
        .commands {
            CommandGroup(replacing: .appSettings) {
                Button("Settings…") {
                    viewModel.openSettings()
                }
                .keyboardShortcut(",", modifiers: .command)
            }

            CommandGroup(replacing: .newItem) {
                Button("Search or Install from URL…") {
                    viewModel.closeSettings()
                    NotificationCenter.default.post(name: .focusUnifiedInput, object: nil)
                }
                .keyboardShortcut("k", modifiers: .command)

                Button("Open .dmg File…") {
                    openDmgPicker()
                }
                .keyboardShortcut("o", modifiers: .command)

                Divider()

                Button("Check for Updates") {
                    viewModel.closeSettings()
                    viewModel.checkForUpdates()
                }
                .keyboardShortcut("r", modifiers: .command)
            }
        }
    }

    private func openDmgPicker() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [DmgDefaultHandler.udifType, DmgDefaultHandler.dmgExtensionType]
        panel.prompt = "Inspect .dmg"
        if panel.runModal() == .OK, let url = panel.url {
            viewModel.handleIncomingDmgFile(url)
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private weak var viewModel: StoreViewModel?
    private var pendingUpdateAll = false
    private var pendingURLs: [URL] = []

    func bind(viewModel: StoreViewModel) {
        self.viewModel = viewModel

        if pendingUpdateAll {
            pendingUpdateAll = false
            Task { @MainActor in
                viewModel.closeSettings()
                viewModel.updateAll()
            }
        }

        if !pendingURLs.isEmpty {
            let queued = pendingURLs
            pendingURLs.removeAll()
            Task { @MainActor in
                for url in queued {
                    viewModel.handleIncomingURL(url)
                }
            }
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let args = CommandLine.arguments
        if args.contains("--check") {
            NSApp.setActivationPolicy(.prohibited)
            for window in NSApp.windows {
                window.close()
            }
            runHeadlessCoreCheckAndExit()
            return
        }

        #if WEBSITE_CAPTURE
        Task { @MainActor in await captureWebsitePreview() }
        #else
        NotificationManager.shared.configure()
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)

        if let idx = args.firstIndex(of: "--open-url"), idx + 1 < args.count,
           let url = URL(string: args[idx + 1]) {
            enqueueOrDispatch(url: url)
        }

        NotificationManager.shared.onOpenRequested = {
            NSApp.activate(ignoringOtherApps: true)
        }

        NotificationManager.shared.onUpdateAllRequested = { [weak self] in
            NSApp.activate(ignoringOtherApps: true)
            if let vm = self?.viewModel {
                Task { @MainActor in
                    vm.closeSettings()
                    vm.updateAll()
                }
            } else {
                self?.pendingUpdateAll = true
            }
        }

        Task {
            _ = await NotificationManager.shared.requestAuthorizationIfNeeded()
        }
        #endif
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        NSApp.activate(ignoringOtherApps: true)
        for url in urls {
            enqueueOrDispatch(url: url)
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        !CommandLine.arguments.contains("--check")
    }

    func applicationWillTerminate(_ notification: Notification) {
        viewModel?.shutdownWorkers()
    }

    private func enqueueOrDispatch(url: URL) {
        if let vm = viewModel {
            Task { @MainActor in
                vm.handleIncomingURL(url)
            }
        } else {
            pendingURLs.append(url)
        }
    }

    private func runHeadlessCoreCheckAndExit() {
        guard let coreURL = CoreClient.locateCoreExecutable() else {
            fputs("[nix-app-store] Missing nix-app-store-core helper binary.\n", stderr)
            exit(1)
        }
        let proc = Process()
        proc.executableURL = coreURL
        proc.arguments = ["--check"]
        do {
            try proc.run()
            proc.waitUntilExit()
            exit(proc.terminationStatus)
        } catch {
            fputs("[nix-app-store] Failed to run core check: \(error.localizedDescription)\n", stderr)
            exit(1)
        }
    }
}
