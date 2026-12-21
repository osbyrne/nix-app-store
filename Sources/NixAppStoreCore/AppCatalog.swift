import Foundation

public enum AppCatalog {
    /// Curated macOS apps verified to exist in nixpkgs-unstable for Darwin.
    public static let curatedApps: [CatalogApp] = [
        // Productivity
        CatalogApp(
            name: "Raycast",
            attr: "raycast",
            summary: "Blazingly fast launcher and command bar for macOS",
            category: .productivity,
            symbolName: "bolt.circle.fill"
        ),
        CatalogApp(
            name: "Obsidian",
            attr: "obsidian",
            summary: "Local-first Markdown knowledge base and note taking",
            category: .productivity,
            symbolName: "doc.text.fill"
        ),
        CatalogApp(
            name: "Bitwarden",
            attr: "bitwarden-desktop",
            summary: "Open-source password manager for all your devices",
            category: .productivity,
            symbolName: "lock.shield.fill"
        ),
        CatalogApp(
            name: "AeroSpace",
            attr: "aerospace",
            summary: "i3-like tiling window manager built natively for macOS",
            category: .productivity,
            symbolName: "macwindow.split.2x1"
        ),
        CatalogApp(
            name: "Rectangle",
            attr: "rectangle",
            summary: "Move and resize macOS windows with keyboard shortcuts",
            category: .productivity,
            symbolName: "rectangle.split.2x2.fill"
        ),

        // Developer Tools
        CatalogApp(
            name: "Ghostty",
            attr: "ghostty",
            summary: "Fast, native, GPU-accelerated terminal emulator",
            category: .developer,
            symbolName: "terminal.fill"
        ),
        CatalogApp(
            name: "Zed",
            attr: "zed-editor",
            summary: "High-performance, multiplayer code editor written in Rust",
            category: .developer,
            symbolName: "chevron.left.forwardslash.chevron.right"
        ),
        CatalogApp(
            name: "Visual Studio Code",
            attr: "vscode",
            summary: "Extensible code editor by Microsoft",
            category: .developer,
            symbolName: "curlybraces.square.fill"
        ),
        CatalogApp(
            name: "OrbStack",
            attr: "orbstack",
            summary: "Fast, light way to run Docker containers and Linux VMs on Mac",
            category: .developer,
            symbolName: "shippingbox.fill"
        ),
        CatalogApp(
            name: "WezTerm",
            attr: "wezterm",
            summary: "GPU-accelerated terminal emulator and multiplexer in Rust",
            category: .developer,
            symbolName: "apple.terminal.fill"
        ),
        CatalogApp(
            name: "Alacritty",
            attr: "alacritty",
            summary: "Minimal, GPU-accelerated terminal emulator",
            category: .developer,
            symbolName: "terminal"
        ),
        CatalogApp(
            name: "Kitty",
            attr: "kitty",
            summary: "Fast, feature-rich GPU-based terminal emulator",
            category: .developer,
            symbolName: "terminal.fill"
        ),
        CatalogApp(
            name: "Bruno",
            attr: "bruno",
            summary: "Fast, Git-friendly open-source API client",
            category: .developer,
            symbolName: "network"
        ),
        CatalogApp(
            name: "TablePlus",
            attr: "tableplus",
            summary: "Native GUI client for Postgres, MySQL, SQLite, and more",
            category: .developer,
            symbolName: "cylinder.split.1x2.fill"
        ),
        CatalogApp(
            name: "UTM",
            attr: "utm",
            summary: "Full-featured virtual machine host for Apple Silicon and Intel",
            category: .developer,
            symbolName: "desktopcomputer"
        ),

        // Browsers
        CatalogApp(
            name: "Firefox",
            attr: "firefox-bin",
            summary: "Fast, independent, privacy-respecting web browser",
            category: .browsers,
            symbolName: "flame.fill"
        ),
        CatalogApp(
            name: "Brave",
            attr: "brave",
            summary: "Privacy-oriented Chromium browser with built-in ad blocking",
            category: .browsers,
            symbolName: "shield.lefthalf.filled"
        ),

        // Communication
        CatalogApp(
            name: "Slack",
            attr: "slack",
            summary: "Team messaging and workplace collaboration",
            category: .communication,
            symbolName: "number.square.fill"
        ),
        CatalogApp(
            name: "Discord",
            attr: "discord",
            summary: "Voice, video, and text chat for communities",
            category: .communication,
            symbolName: "headphones.circle.fill"
        ),
        CatalogApp(
            name: "Telegram",
            attr: "telegram-desktop",
            summary: "Fast, cloud-synced desktop messaging app",
            category: .communication,
            symbolName: "paperplane.fill"
        ),

        // Media & Design
        CatalogApp(
            name: "IINA",
            attr: "iina",
            summary: "Modern native media player built specifically for macOS",
            category: .media,
            symbolName: "play.circle.fill"
        ),
        CatalogApp(
            name: "VLC",
            attr: "vlc-bin",
            summary: "Universal open-source multimedia player",
            category: .media,
            symbolName: "film.fill"
        ),
        CatalogApp(
            name: "Spotify",
            attr: "spotify",
            summary: "Music and podcast streaming desktop app",
            category: .media,
            symbolName: "music.note.list"
        ),
        CatalogApp(
            name: "Blender",
            attr: "blender",
            summary: "Free and open-source 3D creation suite",
            category: .media,
            symbolName: "cube.transparent.fill"
        ),
        CatalogApp(
            name: "GIMP",
            attr: "gimp",
            summary: "GNU Image Manipulation Program",
            category: .media,
            symbolName: "paintbrush.fill"
        ),
        CatalogApp(
            name: "Inkscape",
            attr: "inkscape",
            summary: "Open-source SVG vector graphics editor",
            category: .media,
            symbolName: "scribble.variable"
        ),

        // Utilities
        CatalogApp(
            name: "Stats",
            attr: "stats",
            summary: "Native macOS system monitor in your menu bar",
            category: .utilities,
            symbolName: "gauge.with.dots.needle.67percent"
        ),
        CatalogApp(
            name: "Ice",
            attr: "ice-bar",
            summary: "Powerful open-source menu bar manager for macOS",
            category: .utilities,
            symbolName: "menubar.rectangle"
        ),
        CatalogApp(
            name: "Maccy",
            attr: "maccy",
            summary: "Lightweight open-source clipboard manager for macOS",
            category: .utilities,
            symbolName: "doc.on.clipboard.fill"
        ),
        CatalogApp(
            name: "AltTab",
            attr: "alt-tab-macos",
            summary: "Windows-style Alt-Tab window switcher for macOS",
            category: .utilities,
            symbolName: "rectangle.on.rectangle"
        ),
        CatalogApp(
            name: "Wireshark",
            attr: "wireshark",
            summary: "Network protocol analyzer and packet inspector",
            category: .utilities,
            symbolName: "waveform.path.ecg"
        )
    ]

    public static func filteredCurated(category: AppCategory, query: String) -> [CatalogApp] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return curatedApps.filter { app in
            let matchesCategory = (category == .all || app.category == category)
            guard matchesCategory else { return false }
            if trimmed.isEmpty { return true }
            return app.name.lowercased().contains(trimmed)
                || app.attr.lowercased().contains(trimmed)
                || app.summary.lowercased().contains(trimmed)
        }
    }

    private struct NixSearchEntry: Decodable {
        let pname: String
        let version: String
        let description: String
    }

    /// Runs `nix search --json github:NixOS/nixpkgs/nixpkgs-unstable <query>`
    /// to search the full nixpkgs catalog live.
    public static func searchNixpkgs(
        query: String,
        config: AppConfig,
        limit: Int = 40
    ) async throws -> [CatalogApp] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        let env: [String: String] = config.allowUnfree ? ["NIXPKGS_ALLOW_UNFREE": "1"] : [:]

        // Prefer flake's pinned nixpkgs if available, else nixpkgs-unstable
        let flakeRef = "github:NixOS/nixpkgs/nixpkgs-unstable"
        let result = try ProcessRunner.runCapturingOutput(
            executable: config.nixBin,
            arguments: [
                "--extra-experimental-features", "nix-command flakes",
                "search", "--json", flakeRef, trimmed
            ],
            environment: env
        )

        guard result.exitCode == 0 else {
            throw ProcessError("nix search failed: \(result.stderr.trimmingCharacters(in: .whitespacesAndNewlines))")
        }

        return try parseNixSearchJSON(result.stdout, query: trimmed, limit: limit)
    }

    public static func parseNixSearchJSON(
        _ jsonString: String,
        query: String,
        limit: Int = 40
    ) throws -> [CatalogApp] {
        guard let data = jsonString.data(using: .utf8) else {
            return []
        }
        let decoded = try JSONDecoder().decode([String: NixSearchEntry].self, from: data)
        let loweredQuery = query.lowercased()

        let mapped: [CatalogApp] = decoded.compactMap { fullAttr, entry in
            // fullAttr looks like: legacyPackages.aarch64-darwin.raycast
            let attr = stripLegacyPackagesPrefix(fullAttr)
            guard !attr.isEmpty else { return nil }
            let displayName = entry.pname.isEmpty ? attr : entry.pname
            return CatalogApp(
                name: displayName,
                attr: attr,
                summary: entry.description.isEmpty ? "Nix package \(attr)" : entry.description,
                category: .all,
                symbolName: "shippingbox.fill",
                version: entry.version.isEmpty ? nil : entry.version,
                isFromLiveSearch: true
            )
        }

        let sorted = mapped.sorted { lhs, rhs in
            let lExact = lhs.attr.lowercased() == loweredQuery || lhs.name.lowercased() == loweredQuery
            let rExact = rhs.attr.lowercased() == loweredQuery || rhs.name.lowercased() == loweredQuery
            if lExact != rExact { return lExact }

            let lPrefix = lhs.attr.lowercased().hasPrefix(loweredQuery)
            let rPrefix = rhs.attr.lowercased().hasPrefix(loweredQuery)
            if lPrefix != rPrefix { return lPrefix }

            // Prefer top-level attrs over deeply nested sub-attrs
            let lDepth = lhs.attr.filter { $0 == "." }.count
            let rDepth = rhs.attr.filter { $0 == "." }.count
            if lDepth != rDepth { return lDepth < rDepth }

            return lhs.attr.localizedCaseInsensitiveCompare(rhs.attr) == .orderedAscending
        }

        return Array(sorted.prefix(limit))
    }

    private static func stripLegacyPackagesPrefix(_ fullAttr: String) -> String {
        let parts = fullAttr.split(separator: ".", maxSplits: 2, omittingEmptySubsequences: false)
        if parts.count == 3 && parts[0] == "legacyPackages" {
            return String(parts[2])
        }
        return fullAttr
    }
}
