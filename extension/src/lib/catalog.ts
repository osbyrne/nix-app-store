import type { DetectionResult, InstallOption } from "./protocol";

export interface CatalogEntry {
  readonly name: string;
  readonly attr: string;
  readonly summary: string;
  /** Hostname matches (exact or subdomain) or host/pathPrefix */
  readonly domains: ReadonlyArray<string>;
  /** Optional GitHub owner/repo (lowercase) */
  readonly githubRepo?: string;
}

export const CATALOG: ReadonlyArray<CatalogEntry> = [
  // Productivity
  {
    name: "Raycast",
    attr: "raycast",
    summary: "Blazingly fast launcher and command bar for macOS",
    domains: ["raycast.com"],
  },
  {
    name: "Obsidian",
    attr: "obsidian",
    summary: "Local-first Markdown knowledge base and note taking",
    domains: ["obsidian.md"],
  },
  {
    name: "Bitwarden",
    attr: "bitwarden-desktop",
    summary: "Open-source password manager for all your devices",
    domains: ["bitwarden.com"],
    githubRepo: "bitwarden/clients",
  },
  {
    name: "AeroSpace",
    attr: "aerospace",
    summary: "i3-like tiling window manager built natively for macOS",
    domains: ["nikitabobko.github.io/AeroSpace"],
    githubRepo: "nikitabobko/aerospace",
  },
  {
    name: "Rectangle",
    attr: "rectangle",
    summary: "Move and resize macOS windows with keyboard shortcuts",
    domains: ["rectangleapp.com"],
    githubRepo: "rxhanson/rectangle",
  },
  {
    name: "Linear",
    attr: "linear",
    summary: "Issue tracking and project planning built for speed",
    domains: ["linear.app"],
  },
  {
    name: "Notion",
    attr: "notion-app-enhanced",
    summary: "All-in-one workspace for notes, docs, and projects",
    domains: ["notion.so/desktop", "notion.com/desktop"],
  },
  {
    name: "1Password",
    attr: "_1password-gui",
    summary: "Password manager and passkey vault",
    domains: ["1password.com"],
  },

  // Developer Tools
  {
    name: "Ghostty",
    attr: "ghostty",
    summary: "Fast, native, GPU-accelerated terminal emulator",
    domains: ["ghostty.org"],
    githubRepo: "ghostty-org/ghostty",
  },
  {
    name: "Zed",
    attr: "zed-editor",
    summary: "High-performance, multiplayer code editor written in Rust",
    domains: ["zed.dev"],
    githubRepo: "zed-industries/zed",
  },
  {
    name: "Visual Studio Code",
    attr: "vscode",
    summary: "Extensible code editor by Microsoft",
    domains: ["code.visualstudio.com"],
    githubRepo: "microsoft/vscode",
  },
  {
    name: "Cursor",
    attr: "code-cursor",
    summary: "AI-first code editor built on VS Code",
    domains: ["cursor.com", "cursor.sh"],
  },
  {
    name: "OrbStack",
    attr: "orbstack",
    summary: "Fast, light way to run Docker containers and Linux VMs on Mac",
    domains: ["orbstack.dev"],
  },
  {
    name: "WezTerm",
    attr: "wezterm",
    summary: "GPU-accelerated terminal emulator and multiplexer in Rust",
    domains: ["wezfurlong.org/wezterm", "wezterm.org"],
    githubRepo: "wezterm/wezterm",
  },
  {
    name: "Alacritty",
    attr: "alacritty",
    summary: "Minimal, GPU-accelerated terminal emulator",
    domains: ["alacritty.org"],
    githubRepo: "alacritty/alacritty",
  },
  {
    name: "Kitty",
    attr: "kitty",
    summary: "Fast, feature-rich GPU-based terminal emulator",
    domains: ["sw.kovidgoyal.net/kitty"],
    githubRepo: "kovidgoyal/kitty",
  },
  {
    name: "Warp",
    attr: "warp-terminal",
    summary: "Modern Rust-based terminal with blocks and workflows",
    domains: ["warp.dev"],
  },
  {
    name: "Bruno",
    attr: "bruno",
    summary: "Fast, Git-friendly open-source API client",
    domains: ["usebruno.com"],
    githubRepo: "usebruno/bruno",
  },
  {
    name: "TablePlus",
    attr: "tableplus",
    summary: "Native GUI client for Postgres, MySQL, SQLite, and more",
    domains: ["tableplus.com"],
  },
  {
    name: "UTM",
    attr: "utm",
    summary: "Full-featured virtual machine host for Apple Silicon and Intel",
    domains: ["mac.getutm.app", "getutm.app"],
    githubRepo: "utmapp/utm",
  },
  {
    name: "Figma",
    attr: "figma",
    summary: "Collaborative interface design tool",
    domains: ["figma.com/downloads"],
  },
  {
    name: "Docker Desktop",
    attr: "docker",
    summary: "Container runtime and development platform",
    domains: ["docker.com/products/docker-desktop"],
  },

  // Browsers
  {
    name: "Firefox",
    attr: "firefox-bin",
    summary: "Fast, independent, privacy-respecting web browser",
    domains: ["firefox.com", "mozilla.org/firefox", "mozilla.org/en-US/firefox"],
  },
  {
    name: "Brave",
    attr: "brave",
    summary: "Privacy-oriented Chromium browser with built-in ad blocking",
    domains: ["brave.com"],
    githubRepo: "brave/brave-browser",
  },

  // Communication
  {
    name: "Slack",
    attr: "slack",
    summary: "Team messaging and workplace collaboration",
    domains: ["slack.com/downloads"],
  },
  {
    name: "Discord",
    attr: "discord",
    summary: "Voice, video, and text chat for communities",
    domains: ["discord.com/download"],
  },
  {
    name: "Telegram",
    attr: "telegram-desktop",
    summary: "Fast, cloud-synced desktop messaging app",
    domains: ["desktop.telegram.org", "macos.telegram.org"],
    githubRepo: "telegramdesktop/tdesktop",
  },
  {
    name: "Signal",
    attr: "signal-desktop",
    summary: "End-to-end encrypted private messenger",
    domains: ["signal.org"],
    githubRepo: "signalapp/signal-desktop",
  },

  // Media & Design
  {
    name: "IINA",
    attr: "iina",
    summary: "Modern native media player built specifically for macOS",
    domains: ["iina.io"],
    githubRepo: "iina/iina",
  },
  {
    name: "VLC",
    attr: "vlc-bin",
    summary: "Universal open-source multimedia player",
    domains: ["videolan.org"],
  },
  {
    name: "Spotify",
    attr: "spotify",
    summary: "Music and podcast streaming desktop app",
    domains: ["spotify.com/download", "spotify.com/us/download"],
  },
  {
    name: "Blender",
    attr: "blender",
    summary: "Free and open-source 3D creation suite",
    domains: ["blender.org"],
  },
  {
    name: "GIMP",
    attr: "gimp",
    summary: "GNU Image Manipulation Program",
    domains: ["gimp.org"],
  },
  {
    name: "Inkscape",
    attr: "inkscape",
    summary: "Open-source SVG vector graphics editor",
    domains: ["inkscape.org"],
  },
  {
    name: "HandBrake",
    attr: "handbrake",
    summary: "Open-source video transcoder",
    domains: ["handbrake.fr"],
    githubRepo: "handbrake/handbrake",
  },

  // Utilities
  {
    name: "Stats",
    attr: "stats",
    summary: "Native macOS system monitor in your menu bar",
    domains: ["mac-stats.com"],
    githubRepo: "exelban/stats",
  },
  {
    name: "Ice",
    attr: "ice-bar",
    summary: "Powerful open-source menu bar manager for macOS",
    domains: ["icemenubar.app"],
    githubRepo: "jordanbaird/ice",
  },
  {
    name: "Maccy",
    attr: "maccy",
    summary: "Lightweight open-source clipboard manager for macOS",
    domains: ["maccy.app"],
    githubRepo: "p0deje/maccy",
  },
  {
    name: "AltTab",
    attr: "alt-tab-macos",
    summary: "Windows-style Alt-Tab window switcher for macOS",
    domains: ["alt-tab-macos.netlify.app"],
    githubRepo: "lwouis/alt-tab-macos",
  },
  {
    name: "Wireshark",
    attr: "wireshark",
    summary: "Network protocol analyzer and packet inspector",
    domains: ["wireshark.org"],
  },
  {
    name: "Tailscale",
    attr: "tailscale",
    summary: "Zero-config mesh VPN built on WireGuard",
    domains: ["tailscale.com/download"],
  },
  {
    name: "Pearcleaner",
    attr: "pearcleaner",
    summary: "Open-source macOS app cleaner and uninstaller",
    domains: ["itsalin.com/appInfo/?id=pearcleaner"],
    githubRepo: "alienator88/pearcleaner",
  },
  {
    name: "MonitorControl",
    attr: "monitorcontrol",
    summary: "Control external display brightness and volume on macOS",
    domains: ["monitorcontrol.app"],
    githubRepo: "monitorcontrol/monitorcontrol",
  },
  {
    name: "LinearMouse",
    attr: "linearmouse",
    summary: "Customize mouse and trackpad behavior on macOS",
    domains: ["linearmouse.app"],
    githubRepo: "linearmouse/linearmouse",
  },
  {
    name: "NetNewsWire",
    attr: "netnewswire",
    summary: "Free and open-source RSS reader for macOS",
    domains: ["netnewswire.com"],
    githubRepo: "ranchero-software/netnewswire",
  },
  {
    name: "Transmission",
    attr: "transmission_4",
    summary: "Fast, lightweight, open-source BitTorrent client",
    domains: ["transmissionbt.com"],
    githubRepo: "transmission/transmission",
  },
];

function normalizeHost(host: string): string {
  return host.toLowerCase().replace(/^www\./, "");
}

export function domainPatternToMatchPattern(pattern: string): string {
  const slashIdx = pattern.indexOf("/");
  const rawHost = normalizeHost(
    slashIdx === -1 ? pattern : pattern.slice(0, slashIdx),
  );
  const rawPath = slashIdx === -1 ? "/" : pattern.slice(slashIdx);
  const pathWithoutQuery = rawPath.split(/[?#]/)[0] || "/";
  const normalizedPath = pathWithoutQuery.endsWith("*")
    ? pathWithoutQuery
    : `${pathWithoutQuery}*`;

  // Use exact host for explicit subdomains (e.g. code.visualstudio.com, nikitabobko.github.io),
  // and wildcard subdomain (matches both apex and subdomains in Chrome/Firefox) for apex domains.
  const hostPattern = rawHost.split(".").length > 2 ? rawHost : `*.${rawHost}`;
  return `https://${hostPattern}${normalizedPath}`;
}

export function getContentScriptMatches(): string[] {
  const matches = new Set<string>(["https://github.com/*"]);
  const wildcardApexHosts = new Set<string>();

  for (const entry of CATALOG) {
    for (const domain of entry.domains) {
      const pattern = domainPatternToMatchPattern(domain);
      if (pattern.startsWith("https://*.") && pattern.endsWith("/*")) {
        wildcardApexHosts.add(pattern.slice("https://*.".length, -"/*".length));
      }
      matches.add(pattern);
    }
  }

  return [...matches].filter((pattern) => {
    if (!pattern.startsWith("https://") || pattern.startsWith("https://*.")) {
      return true;
    }
    const rest = pattern.slice("https://".length);
    const slashIdx = rest.indexOf("/");
    const host = slashIdx === -1 ? rest : rest.slice(0, slashIdx);
    const path = slashIdx === -1 ? "/*" : rest.slice(slashIdx);
    if (path !== "/*") return true;

    for (const apex of wildcardApexHosts) {
      if (host.endsWith(`.${apex}`)) {
        return false;
      }
    }
    return true;
  });
}

export const CONTENT_SCRIPT_MATCHES: ReadonlyArray<string> =
  getContentScriptMatches();

export function getWebAccessibleResourceMatches(): string[] {
  const origins = new Set<string>();
  for (const pattern of CONTENT_SCRIPT_MATCHES) {
    const rest = pattern.slice("https://".length);
    const slashIdx = rest.indexOf("/");
    const host = slashIdx === -1 ? rest : rest.slice(0, slashIdx);
    origins.add(`https://${host}/*`);
  }
  return [...origins].sort();
}

export const WEB_ACCESSIBLE_RESOURCE_MATCHES: ReadonlyArray<string> =
  getWebAccessibleResourceMatches();

function matchesDomainPattern(url: URL, pattern: string): boolean {
  const normalizedHost = normalizeHost(url.hostname);
  const slashIdx = pattern.indexOf("/");

  if (slashIdx === -1) {
    const patternHost = normalizeHost(pattern);
    return (
      normalizedHost === patternHost ||
      normalizedHost.endsWith(`.${patternHost}`)
    );
  }

  const patternHost = normalizeHost(pattern.slice(0, slashIdx));
  const patternPath = pattern.slice(slashIdx).toLowerCase();
  const hostMatches =
    normalizedHost === patternHost ||
    normalizedHost.endsWith(`.${patternHost}`);

  if (!hostMatches) return false;

  const fullPath = `${url.pathname}${url.search}`.toLowerCase();
  return fullPath.startsWith(patternPath);
}

export function matchCatalogByUrl(url: URL): CatalogEntry | null {
  for (const entry of CATALOG) {
    for (const domain of entry.domains) {
      if (matchesDomainPattern(url, domain)) {
        return entry;
      }
    }
  }
  return null;
}

export function matchCatalogByGithubRepo(ownerRepo: string): CatalogEntry | null {
  const lower = ownerRepo.trim().toLowerCase();
  for (const entry of CATALOG) {
    if (entry.githubRepo === lower) {
      return entry;
    }
  }
  return null;
}

export function catalogEntryToOption(entry: CatalogEntry): InstallOption {
  return {
    kind: "nixpkgs",
    target: entry.attr,
    name: entry.name,
    badge: "nixpkgs",
    detail: null,
  };
}

export function catalogEntryToDetection(
  entry: CatalogEntry,
  hostname: string,
  extraAlternatives: ReadonlyArray<InstallOption> = [],
): DetectionResult {
  return {
    appName: entry.name,
    summary: entry.summary,
    hostname,
    confidence: "high",
    primary: catalogEntryToOption(entry),
    alternatives: [...extraAlternatives],
  };
}
