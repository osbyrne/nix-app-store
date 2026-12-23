import AppKit
import NixAppStoreCore
import SwiftUI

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
        .defaultSize(width: 960, height: 660)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Install from Flake URL...") {
                    viewModel.showCustomFlakeSheet = true
                }
                .keyboardShortcut("i", modifiers: [.command, .shift])

                Button("Check for Updates") {
                    viewModel.selectedTab = .updates
                    viewModel.checkForUpdates()
                }
                .keyboardShortcut("r", modifiers: .command)
            }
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
                viewModel.selectedTab = .updates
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
        NotificationManager.shared.configure()

        let args = CommandLine.arguments
        if args.contains("--check") {
            // Silent background check mode triggered by launchd
            NSApp.setActivationPolicy(.prohibited)
            for window in NSApp.windows {
                window.close()
            }
            Task {
                await runBackgroundCheckAndExit()
            }
            return
        }

        // Interactive GUI mode
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)

        // Support testing custom protocol links from CLI: `--open-url nix-app-store://install?pkg=raycast`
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
                    vm.selectedTab = .updates
                    vm.updateAll()
                }
            } else {
                self?.pendingUpdateAll = true
            }
        }

        Task {
            _ = await NotificationManager.shared.requestAuthorizationIfNeeded()
        }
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

    private func enqueueOrDispatch(url: URL) {
        if let vm = viewModel {
            Task { @MainActor in
                vm.handleIncomingURL(url)
            }
        } else {
            pendingURLs.append(url)
        }
    }

    private func runBackgroundCheckAndExit() async {
        let config = AppConfig.load()
        let checker = UpdateChecker(config: config)
        do {
            let result = try await checker.checkForUpdates { line in
                fputs("[nix-app-store] \(line)\n", stderr)
            }
            if result.hasAnyUpdate {
                await NotificationManager.shared.notifyUpdatesAvailable(result)
                // Allow UserNotifications a moment to dispatch before exit
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            }
            exit(0)
        } catch {
            fputs("[nix-app-store] Check failed: \(error.localizedDescription)\n", stderr)
            exit(1)
        }
    }
}
