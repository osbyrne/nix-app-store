export type AppCategory =
  | "All"
  | "Productivity"
  | "Developer"
  | "Browsers"
  | "Communication"
  | "Media"
  | "Utilities";

export const CATEGORIES: ReadonlyArray<AppCategory> = [
  "All",
  "Productivity",
  "Developer",
  "Browsers",
  "Communication",
  "Media",
  "Utilities",
];

export interface CatalogApp {
  readonly name: string;
  readonly attr: string;
  readonly summary: string;
  readonly category: Exclude<AppCategory, "All">;
  readonly monogram: string;
}

export const CURATED_APPS: ReadonlyArray<CatalogApp> = [
  {
    name: "Raycast",
    attr: "raycast",
    summary: "Blazingly fast launcher and command bar for macOS",
    category: "Productivity",
    monogram: "R",
  },
  {
    name: "Ghostty",
    attr: "ghostty",
    summary: "Fast, native, GPU-accelerated terminal emulator",
    category: "Developer",
    monogram: "G",
  },
  {
    name: "Zed",
    attr: "zed-editor",
    summary: "High-performance, multiplayer code editor in Rust",
    category: "Developer",
    monogram: "Z",
  },
  {
    name: "Obsidian",
    attr: "obsidian",
    summary: "Local-first Markdown knowledge base and note taking",
    category: "Productivity",
    monogram: "O",
  },
  {
    name: "OrbStack",
    attr: "orbstack",
    summary: "Fast, light Docker containers and Linux VMs on Mac",
    category: "Developer",
    monogram: "OS",
  },
  {
    name: "AeroSpace",
    attr: "aerospace",
    summary: "i3-like tiling window manager built natively for macOS",
    category: "Productivity",
    monogram: "A",
  },
  {
    name: "Firefox",
    attr: "firefox-bin",
    summary: "Fast, independent, privacy-respecting web browser",
    category: "Browsers",
    monogram: "Fx",
  },
  {
    name: "IINA",
    attr: "iina",
    summary: "Modern native media player built specifically for macOS",
    category: "Media",
    monogram: "I",
  },
  {
    name: "Bitwarden",
    attr: "bitwarden-desktop",
    summary: "Open-source password manager for all your devices",
    category: "Productivity",
    monogram: "B",
  },
  {
    name: "Bruno",
    attr: "bruno",
    summary: "Fast, Git-friendly open-source API client",
    category: "Developer",
    monogram: "Br",
  },
  {
    name: "Slack",
    attr: "slack",
    summary: "Team messaging and workplace collaboration",
    category: "Communication",
    monogram: "S",
  },
  {
    name: "Stats",
    attr: "stats",
    summary: "Native macOS system monitor in your menu bar",
    category: "Utilities",
    monogram: "St",
  },
  {
    name: "Maccy",
    attr: "maccy",
    summary: "Lightweight open-source clipboard manager for macOS",
    category: "Utilities",
    monogram: "M",
  },
  {
    name: "Ice",
    attr: "ice-bar",
    summary: "Powerful open-source menu bar manager for macOS",
    category: "Utilities",
    monogram: "Ic",
  },
];

export interface PendingUpdate {
  readonly name: string;
  readonly attr: string;
  readonly from: string;
  readonly to: string;
}

export const INITIAL_UPDATES: ReadonlyArray<PendingUpdate> = [
  {
    name: "Ghostty",
    attr: "ghostty",
    from: "1.1.2",
    to: "1.1.3",
  },
  {
    name: "Zed",
    attr: "zed-editor",
    from: "0.181.4",
    to: "0.182.0",
  },
];

export const INITIAL_INSTALLED: ReadonlyArray<string> = [
  "raycast",
  "ghostty",
  "zed-editor",
  "stats",
];

export const SETUP_CHECKS = [
  {
    title: "Determinate Nix",
    detail: "Installed at /nix/var/nix with nix.enable = false so Determinate manages the daemon cleanly.",
    status: "Ready",
  },
  {
    title: "nix-darwin Flake",
    detail: "Self-contained flake initialized at ~/.config/nix-app-store with apps.json manifest.",
    status: "Linked",
  },
  {
    title: "Background Update Agent",
    detail: "LaunchAgent checks updates in an isolated temp directory without touching flake.lock.",
    status: "Active",
  },
] as const;

export const FEATURES = [
  {
    title: "Idiomatic Determinate Nix Bootstrap",
    body: "Detects and installs Determinate Nix with nix.enable = false and bootstraps nix-darwin from a self-contained flake at ~/.config/nix-app-store.",
  },
  {
    title: "Declarative apps.json with Rollback",
    body: "Every install and removal updates apps.json and locks custom flake inputs in flake.nix, rolling back automatically if darwin-rebuild fails or Touch ID is canceled.",
  },
  {
    title: "Curated Catalog + Live nixpkgs Search",
    body: "Browse 30+ verified macOS apps across Productivity, Developer, Media, and Utilities, or press Return to query all of nixpkgs-unstable live.",
  },
  {
    title: "Safe Background Update Notifications",
    body: "Checks for newer package revisions inside an isolated temporary directory without mutating your real flake.lock, then notifies you with a 1-click Update All action.",
  },
] as const;

export const FAQ_ITEMS = [
  {
    question: "How does Nix App Store work with Determinate Nix?",
    answer:
      "Nix App Store is designed around Determinate Nix from the start. Its generated nix-darwin configuration sets nix.enable = false so Determinate Nix stays in charge of the daemon while nix-darwin manages your installed macOS apps.",
  },
  {
    question: "Can I use it with my existing nix-darwin dotfiles?",
    answer:
      "Yes. Import github:osbyrne/nix-app-store as a flake input, enable services.nix-app-store, and point flakePath, hostName, and manifestFile to your repository. Installs from the GUI stay declarative in your own flake.",
  },
  {
    question: "What happens if an install fails or I cancel Touch ID?",
    answer:
      "Before running darwin-rebuild switch, Nix App Store snapshots apps.json and flake.nix. If the build fails or you dismiss the Touch ID privilege prompt, your manifest and flake automatically roll back.",
  },
  {
    question: "Are nix-app-store:// links safe to click?",
    answer:
      "Every incoming nix-app-store:// URL is strictly validated and always opens a confirmation sheet displaying the exact flake URL, output attribute, and package target before any Nix command runs.",
  },
  {
    question: "Does background update checking modify my flake.lock?",
    answer:
      "No. Update checks run inside an isolated temporary copy of your flake so your working flake.lock stays untouched until you click Update All.",
  },
] as const;

export const NIX_RUN_CMD = "nix run github:osbyrne/nix-app-store";
export const NIX_BUILD_CMD = "nix build github:osbyrne/nix-app-store";
export const REPO_URL = "https://github.com/osbyrne/nix-app-store";
export const CLANKER_INSTALL_PROMPT = `Install Nix App Store (github:osbyrne/nix-app-store) on this Mac using idiomatic Nix:

1. Check if I already have a nix-darwin flake (for example in ~/dotfiles, ~/.config/nix-darwin, or /etc/nix-darwin).
2. If I have an existing nix-darwin flake:
   - Add \`nix-app-store.url = "github:osbyrne/nix-app-store";\` to \`inputs\`.
   - Import \`nix-app-store.darwinModules.default\` in my darwinConfiguration modules.
   - Enable \`services.nix-app-store\` with \`enable = true;\`, \`flakePath\` set to my flake directory, \`hostName\` set to my darwinConfiguration host, and \`manifestFile = ./apps.json;\` (create an empty \`{ "version": 1, "apps": [] }\` manifest if needed).
   - Keep \`nix.enable = false;\` if Determinate Nix manages my daemon, then run \`darwin-rebuild switch\` to apply.
3. If I do not have a nix-darwin flake yet:
   - Verify Determinate Nix is installed with flakes enabled, then launch \`nix run github:osbyrne/nix-app-store\` so it can bootstrap a self-contained nix-darwin flake at ~/.config/nix-app-store.
4. Verify "Nix App Store.app" is installed and ready to launch.`;
export const LATEST_RELEASE_URL = `${REPO_URL}/releases/latest`;
export const LATEST_RELEASE_API_URL =
  "https://api.github.com/repos/osbyrne/nix-app-store/releases/latest";
export const DEFAULT_DMG_DOWNLOAD_URL = "/download";

export interface LatestDmgRelease {
  readonly version: string | null;
  readonly dmgUrl: string;
  readonly dmgName: string | null;
}

interface GitHubReleaseAssetLike {
  readonly name?: unknown;
  readonly browser_download_url?: unknown;
}

interface GitHubReleaseLike {
  readonly tag_name?: unknown;
  readonly html_url?: unknown;
  readonly assets?: unknown;
}

export function extractLatestDmgRelease(payload: unknown): LatestDmgRelease {
  if (!payload || typeof payload !== "object") {
    return { version: null, dmgUrl: DEFAULT_DMG_DOWNLOAD_URL, dmgName: null };
  }
  const data = payload as GitHubReleaseLike;
  const version = typeof data.tag_name === "string" && data.tag_name.length > 0 ? data.tag_name : null;
  const assets = Array.isArray(data.assets) ? (data.assets as ReadonlyArray<GitHubReleaseAssetLike>) : [];
  const dmgAsset =
    assets.find(
      (asset) =>
        typeof asset.name === "string" &&
        asset.name.endsWith("-macos-arm64.dmg") &&
        typeof asset.browser_download_url === "string",
    ) ??
    assets.find(
      (asset) =>
        typeof asset.name === "string" &&
        asset.name.endsWith("-universal.dmg") &&
        typeof asset.browser_download_url === "string",
    ) ??
    assets.find(
      (asset) =>
        typeof asset.name === "string" &&
        asset.name.endsWith(".dmg") &&
        typeof asset.browser_download_url === "string",
    );

  const fallbackUrl =
    typeof data.html_url === "string" && data.html_url.length > 0
      ? data.html_url
      : DEFAULT_DMG_DOWNLOAD_URL;

  return {
    version,
    dmgUrl:
      typeof dmgAsset?.browser_download_url === "string"
        ? dmgAsset.browser_download_url
        : fallbackUrl,
    dmgName: typeof dmgAsset?.name === "string" ? dmgAsset.name : null,
  };
}

export const DARWIN_MODULE_SNIPPET = `{
  inputs.nix-app-store.url = "github:osbyrne/nix-app-store";

  outputs = { self, nix-darwin, nix-app-store, ... }: {
    darwinConfigurations."my-mac" = nix-darwin.lib.darwinSystem {
      modules = [
        nix-app-store.darwinModules.default
        {
          services.nix-app-store = {
            enable = true;
            flakePath = "/Users/you/dotfiles";
            hostName = "my-mac";
            manifestFile = ./apps.json;
          };
        }
      ];
    };
  };
}`;

export const protocolModes = ["flake", "github", "nixpkgs"] as const;
export type ProtocolMode = (typeof protocolModes)[number];
export const protocolOptions = {
  flake: { label: "Custom flake", field: "Flake reference", target: "github:osbyrne/MacUp", name: "MacUp" },
  github: { label: "GitHub release", field: "GitHub repository (owner/repo)", target: "osbyrne/macclean", name: "MacClean" },
  nixpkgs: { label: "nixpkgs package", field: "nixpkgs attribute", target: "raycast", name: "Raycast" },
} as const;

export function buildProtocolUrl(
  mode: ProtocolMode,
  target: string,
  displayName: string,
): string {
  const cleanTarget = target.trim() || protocolOptions[mode].target;
  const cleanName = displayName.trim();
  const params = new URLSearchParams();
  params.set(mode === "nixpkgs" ? "pkg" : mode, cleanTarget);
  if (cleanName.length > 0) {
    params.set("name", cleanName);
  }
  return `nix-app-store://install?${params.toString().replaceAll("+", "%20")}`;
}

export function buildHtmlSnippet(url: string, label: string): string {
  const safeLabel = (label.trim() || "App")
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;");
  return `<a href="${url}">Download ${safeLabel} with Nix App Store</a>`;
}

export function buildMarkdownSnippet(url: string, label: string): string {
  const safeLabel = label.trim() || "App";
  return `[Download ${safeLabel} with Nix App Store](${url})`;
}

export function formatAppsJson(installedAttrs: ReadonlyArray<string>): string {
  return JSON.stringify(
    {
      version: 1,
      nixpkgs: [...installedAttrs].sort(),
      flakes: [],
    },
    null,
    2,
  );
}
