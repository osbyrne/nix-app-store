import AppKit
import SwiftUI

extension StoreViewModel {
    func configureWebsitePreview() {
        envStatus = EnvironmentStatus(nixInstalled: true, darwinRebuildInstalled: true,
                                      flakeExists: true, manifestExists: true, launchAgentInstalled: true)
        isDefaultDmgHandler = true
        isNixManagedSelf = true
        hasLoadedInitialState = true
        let examples = [
            ("google-chrome", "Google Chrome", "Web browser"),
            ("tailscale", "Tailscale", "Private mesh network"),
            ("gimp", "GIMP", "Image editor"),
            ("keepassxc", "KeePassXC", "Password manager"),
            ("localsend", "LocalSend", "Share files between nearby devices"),
            ("ollama", "Ollama", "Run language models locally"),
            ("clop", "Clop", "Optimize images, videos and PDFs"),
            ("motrix", "Motrix", "Download manager"),
            ("mole", "Mole", "Mac cleanup and maintenance"),
            ("opencode", "OpenCode", "Coding assistant")
        ]
        manifest.apps = examples.map { attr, name, summary in
            installedBundles[attr] = "scripts/preview-icons/\(name).png"
            return StoreAppEntry(id: attr, name: name, kind: .nixpkgs, attr: attr, description: summary)
        }
    }
}

@MainActor
func captureWebsitePreview() async {
    NSApp.setActivationPolicy(.regular)
    NSApp.activate(ignoringOtherApps: true)
    try? await Task.sleep(for: .seconds(1))
    let window: NSWindow
    if let store = NSApp.windows.first(where: { $0.canBecomeMain && !($0 is NSPanel) }) {
        window = store
    } else {
        let controller = NSHostingController(rootView: ContentView(viewModel: StoreViewModel()))
        window = NSWindow(contentViewController: controller)
        window.titleVisibility = .hidden
        window.toolbarStyle = .unified
        window.toolbar = NSToolbar(identifier: "Preview")
    }
    guard let frame = window.contentView?.superview else { fatalError("Missing window frame") }
    window.setFrame(NSRect(x: 0, y: 0, width: 980, height: 680), display: true)
    window.center()
    window.makeKeyAndOrderFront(nil)
    window.ignoresMouseEvents = true
    for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
        window.appearance = NSAppearance(named: appearance)
        window.makeFirstResponder(nil)
        try? await Task.sleep(for: .seconds(1))
        window.title = "Nix App Store"
        window.titleVisibility = .visible
        window.displayIfNeeded()
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1960, pixelsHigh: 1360,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        bitmap.size = frame.bounds.size
        frame.cacheDisplay(in: frame.bounds, to: bitmap)
        let url = URL(fileURLWithPath: CommandLine.arguments[1]).appendingPathComponent("\(name).png")
        try! bitmap.representation(using: .png, properties: [:])!.write(to: url)
    }
    exit(0)
}
