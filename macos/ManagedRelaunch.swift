import AppKit

/// The stable launch URL can be a symlink into the store or a tracked APFS clone.
struct ManagedBundle: Equatable {
    let url: URL
    let source: String
    let identifier: String

    static func read(_ url: URL, index: [String: String]) -> ManagedBundle? {
        let target = url.resolvingSymlinksInPath().path
        let source = target.hasPrefix("/nix/store/") ? target : index[url.lastPathComponent]
        guard let source, source.hasPrefix("/nix/store/"),
              let data = try? Data(contentsOf: url.appendingPathComponent("Contents/Info.plist")),
              let info = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let id = info["CFBundleIdentifier"] as? String, !id.isEmpty,
              let executable = info["CFBundleExecutable"] as? String,
              !executable.contains("/"), !executable.isEmpty,
              FileManager.default.isExecutableFile(atPath: url.appendingPathComponent("Contents/MacOS").appendingPathComponent(executable).path)
        else { return nil }
        return ManagedBundle(url: url, source: source, identifier: id)
    }

    func replaces(_ previous: ManagedBundle) -> Bool {
        url == previous.url && identifier == previous.identifier && source != previous.source
    }

    static func index(in directory: URL) -> [String: String] {
        let file = directory.appendingPathComponent(".nix-app-store-managed.json")
        guard let data = try? Data(contentsOf: file) else { return [:] }
        return (try? JSONDecoder().decode([String: String].self, from: data)) ?? [:]
    }
}

@MainActor
struct ManagedRelaunch {
    let running: NSRunningApplication
    let before: ManagedBundle

    static func capture(
        user: URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications/Nix App Store Apps")
    ) -> [Self] {
        let index = ManagedBundle.index(in: user)
        let roots = [user, user.appendingPathComponent("Applications"), URL(fileURLWithPath: "/Applications/Nix Apps")]
        return NSWorkspace.shared.runningApplications.compactMap { app in
            guard let url = app.bundleURL, url.pathExtension == "app", !app.isTerminated else { return nil }
            let resolved = url.resolvingSymlinksInPath().path
            for root in roots {
                let launch = root.appendingPathComponent(url.lastPathComponent)
                guard launch.resolvingSymlinksInPath().path == resolved,
                      let bundle = ManagedBundle.read(launch, index: root == user ? index : [:]),
                      bundle.identifier == app.bundleIdentifier else { continue }
                return Self(running: app, before: bundle)
            }
            return nil
        }
    }

    var changed: Bool {
        let index = ManagedBundle.index(in: before.url.deletingLastPathComponent())
        return ManagedBundle.read(before.url, index: index)?.replaces(before) == true
    }

    func restart(log: (String) -> Void) async {
        guard !running.isTerminated, changed else { return }
        let name = before.url.lastPathComponent
        guard NSRunningApplication.runningApplications(withBundleIdentifier: before.identifier).count == 1 else {
            log("Multiple copies of \(name) are running. Reopen the updated copy manually.")
            return
        }
        guard running.terminate() else {
            log("Reopen \(name) manually. It declined to quit.")
            return
        }
        for _ in 0..<100 {
            if running.isTerminated { break }
            try? await Task.sleep(for: .milliseconds(100))
        }
        guard running.isTerminated, changed else {
            log("Could not confirm a safe restart for \(name). Reopen it manually.")
            return
        }
        guard NSRunningApplication.runningApplications(withBundleIdentifier: before.identifier).isEmpty else { return }
        do {
            let config = NSWorkspace.OpenConfiguration()
            config.activates = false
            _ = try await NSWorkspace.shared.openApplication(at: before.url, configuration: config)
        } catch { log("Could not reopen \(name). \(error.localizedDescription)") }
    }

    func scheduleStoreRestart() throws {
        let waiter = Process()
        waiter.executableURL = URL(fileURLWithPath: "/bin/sh")
        waiter.arguments = ["-c", """
            trap '' HUP
            i=0
            while kill -0 "$1" 2>/dev/null; do
                i=$((i + 1))
                [ "$i" -lt 300 ] || exit 1
                sleep 0.1
            done
            for attempt in 1 2 3 4 5; do
                /usr/bin/open "$2" && exit 0
                sleep 0.2
            done
            exit 1
            """, "relaunch", String(running.processIdentifier), before.url.path]
        waiter.standardInput = FileHandle.nullDevice
        waiter.standardOutput = FileHandle.nullDevice
        waiter.standardError = FileHandle.nullDevice
        try waiter.run()
    }
}
