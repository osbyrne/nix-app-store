export interface ProtocolParamSpec {
  readonly name: string;
  readonly aliases: string;
  readonly required: string;
  readonly rules: string;
  readonly example: string;
}

export const PROTOCOL_PARAMS: ReadonlyArray<ProtocolParamSpec> = [
  {
    name: "github",
    aliases: "none",
    required: "Required for GitHub releases",
    rules: "Use owner/repo for an app distributed through GitHub Releases.",
    example: "osbyrne/macclean",
  },
  {
    name: "flake",
    aliases: "none",
    required: "Required for custom flakes",
    rules:
      "Allowed prefixes: github:, gitlab:, sourcehut:, https://, git+https://. Max 300 characters. No whitespace or shell/Nix injection characters. github: and gitlab: require at least owner/repo. Optional #outputAttr suffix selects a package output.",
    example: "github:osbyrne/MacUp",
  },
  {
    name: "pkg",
    aliases: "package, attr",
    required: "Required for nixpkgs; optional output override for flakes",
    rules:
      "Allowed characters: A-Z, a-z, 0-9, ., _, +, -. Max 128 characters. No .. or leading/trailing dot. For flakes, overrides the output attribute under packages.<system>.<pkg> (defaults to default).",
    example: "raycast",
  },
  {
    name: "name",
    aliases: "none",
    required: "Optional",
    rules:
      "Human-readable display name shown in the native confirmation dialog. Trimmed to at most 80 characters. Automatically inferred from the flake repo or package attribute when omitted.",
    example: "MacUp",
  },
  {
    name: "description",
    aliases: "desc",
    required: "Optional",
    rules: "Short description displayed inside the native macOS install confirmation sheet.",
    example: "Menu bar utility for macOS",
  },
];

export const FLAKE_APP_SNIPPET = `{
  description = "My Mac App";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";

  outputs = { self, nixpkgs }:
    let
      forDarwin = f: nixpkgs.lib.genAttrs [ "aarch64-darwin" "x86_64-darwin" ] (
        system: f (import nixpkgs { inherit system; })
      );
    in
    {
      packages = forDarwin (pkgs: {
        default = pkgs.stdenvNoCC.mkDerivation {
          pname = "my-mac-app";
          version = "1.0.0";
          src = self;

          installPhase = ''
            mkdir -p $out/Applications
            cp -R MyMacApp.app $out/Applications/
          '';
        };
      });
    };
}`;

export const HTML_BUTTON_SNIPPET = `<a
  href="nix-app-store://install?flake=github%3Aowner%2Frepo&amp;name=My%20App"
  style="display:inline-flex;align-items:center;gap:8px;padding:10px 18px;border-radius:10px;background:#2563eb;color:#ffffff;font-family:-apple-system,BlinkMacSystemFont,sans-serif;font-size:14px;font-weight:600;text-decoration:none;"
>
  <svg width="16" height="16" viewBox="0 0 20 20" fill="none" stroke="currentColor" stroke-width="1.65" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">
    <path d="M10 2v16M3.07 6l13.86 8M16.93 6 3.07 14"/>
    <path d="M7.8 3.6 10 5.8l2.2-2.2M7.8 16.4 10 14.2l2.2 2.2M16.64 8.71l-3-.81.8-3.01M3.36 11.29l3 .81-.8 3.01M16.64 11.29l-3 .81.8 3.01M3.36 8.71l3-.81-.8-3.01"/>
  </svg>
  Install with Nix App Store
</a>`;

export const REACT_BUTTON_SNIPPET = `interface InstallWithNixButtonProps {
  flake?: string;
  pkg?: string;
  name: string;
  description?: string;
}

export function InstallWithNixButton({
  flake,
  pkg,
  name,
  description,
}: InstallWithNixButtonProps) {
  const params = new URLSearchParams();
  if (flake) params.set("flake", flake);
  if (pkg) params.set("pkg", pkg);
  if (name) params.set("name", name);
  if (description) params.set("description", description);

  const href = \`nix-app-store://install?\${params.toString()}\`;

  return (
    <div>
      <a href={href} className="nix-app-store-button">
        Install {name} with Nix App Store
      </a>
      <p>
        Need Nix App Store?{" "}
        <a href="https://nixappstore.osbyrne.workers.dev/">Download for macOS</a>
      </p>
    </div>
  );
}`;

export const MARKDOWN_BADGE_SNIPPET = `[Install My App with Nix App Store](nix-app-store://install?flake=github%3Aowner%2Frepo&name=My%20App)

<!-- Or with a Shields.io badge -->
[![Install with Nix App Store](https://img.shields.io/badge/Install%20with-Nix%20App%20Store-2563eb?style=for-the-badge&logo=nixos&logoColor=white)](nix-app-store://install?flake=github%3Aowner%2Frepo&name=My%20App)`;

export const TEST_PROTOCOL_COMMANDS = `# Test via macOS LaunchServices (opens installed Nix App Store.app)
open "nix-app-store://install?flake=github%3Aowner%2Frepo&name=My%20App"

# Test a nixpkgs package directly
open "nix-app-store://install?pkg=raycast&name=Raycast"

# Or test against a local Nix build of Nix App Store
./result/bin/nix-app-store --open-url "nix-app-store://install?flake=github%3Aowner%2Frepo&name=My%20App"`;

export const PUBLISH_MARKDOWN_DOC = `# Publish Your macOS App with Nix App Store

> Canonical URL: https://nixappstore.osbyrne.workers.dev/publish
> Raw Markdown: https://nixappstore.osbyrne.workers.dev/publish.md
> Repository: https://github.com/osbyrne/nix-app-store

This guide explains how to add a one-click **"Install with Nix App Store"** button and \`nix-app-store://\` protocol link to any macOS app landing page, web app, or GitHub README. It is written for both developers and LLMs / coding agents.

---

## Quick Start for Developers and Coding Agents

Follow these steps in order:

1. **Choose your package source**:
   - **Option A (nixpkgs)**: Your app is already in \`nixpkgs\` (for example \`raycast\`, \`ghostty\`, \`zed-editor\`, \`iina\`).
   - **Option B (Custom Nix Flake)**: Your repository exposes \`packages.aarch64-darwin.default\` (and optionally \`packages.x86_64-darwin.default\`) containing a macOS \`.app\` bundle inside \`$out/Applications/\`.
2. **Construct a valid \`nix-app-store://install\` URL** with properly URL-encoded query parameters.
3. **Add an "Install with Nix App Store" link/button** to the app's landing page or README, paired with a small helper link to \`https://nixappstore.osbyrne.workers.dev/\` for users who do not have Nix App Store installed yet.
4. **Verify locally on macOS** with \`open "nix-app-store://install?..."\` and confirm the native confirmation dialog displays the expected display name, flake URL or nixpkgs attribute, and output attribute.

---

## 1. \`nix-app-store://\` Protocol Specification

### Supported Install URL Forms

- **GitHub release**
  \`nix-app-store://install?github=owner%2Frepo&name=My%20App\`
- **Custom flake (default package output)**:
  \`\`\`text
  nix-app-store://install?flake=github%3Aowner%2Frepo&name=My%20App
  \`\`\`
- **Custom flake (named package output via \`pkg\`)**:
  \`\`\`text
  nix-app-store://install?flake=github%3Aowner%2Frepo&pkg=my-app&name=My%20App
  \`\`\`
- **Custom flake (named package output via \`#outputAttr\`)**:
  \`\`\`text
  nix-app-store://install?flake=github%3Aowner%2Frepo%23my-app&name=My%20App
  \`\`\`
- **Official \`nixpkgs\` package**:
  \`\`\`text
  nix-app-store://install?pkg=raycast&name=Raycast
  \`\`\`
- **Official \`nixpkgs\` shorthand**:
  \`\`\`text
  nix-app-store://install/raycast
  \`\`\`

### Other Supported Navigation Actions

- \`nix-app-store://updates\` (opens the Updates tab)
- \`nix-app-store://installed\` (opens the Installed tab)
- \`nix-app-store://setup\` or \`nix-app-store://settings\` (opens Environment Setup)
- \`nix-app-store://search?q=ghostty\` (opens Discover and searches for \`ghostty\`)

### Query Parameters and Validation Rules

Nix App Store strictly validates every incoming \`nix-app-store://\` URL before displaying the confirmation dialog:

| Parameter | Aliases | Requirement | Validation Rules | Example |
| --- | --- | --- | --- | --- |
| \`flake\` | none | Required for custom flakes | Allowed prefixes: \`github:\`, \`gitlab:\`, \`sourcehut:\`, \`https://\`, \`git+https://\`. Max 300 chars. No whitespace or shell/Nix injection characters (\`"'\\\`$;|&<>\\\\{}()[]!\`). \`github:\` and \`gitlab:\` require at least \`owner/repo\`. | \`github:osbyrne/MacUp\` |
| \`pkg\` | \`package\`, \`attr\` | Required for nixpkgs; optional output override for flakes | Allowed chars: \`A-Z\`, \`a-z\`, \`0-9\`, \`.\`, \`_\`, \`+\`, \`-\`. Max 128 chars. No \`..\` and no leading or trailing \`.\`. For flakes, selects \`packages.<system>.<pkg>\` (defaults to \`default\`). | \`raycast\` |
| \`name\` | none | Optional | Display name shown in the confirmation sheet. Trimmed to max 80 chars. Automatically inferred if omitted. | \`MacUp\` |
| \`description\` | \`desc\` | Optional | Short subtitle displayed in the native confirmation sheet. | \`Menu bar utility for macOS\` |

### URL Encoding Rules

- Always use \`URLSearchParams\` (or equivalent percent-encoding) when building the query string.
- In particular, encode \`:\` as \`%3A\`, \`/\` as \`%2F\`, \`#\` as \`%23\`, and spaces as \`%20\` or \`+\`.
- Never embed unescaped HTML special characters inside \`href="..."\` (in HTML, escape \`&\` as \`&amp;\`).

---

## 2. Packaging a macOS App as a Nix Flake

When a user approves a custom flake install in Nix App Store:

1. Nix App Store adds your flake URL as an input in \`~/.config/nix-app-store/flake.nix\`.
2. It records the app entry in \`~/.config/nix-app-store/apps.json\` (with \`kind: "flake"\`, \`flakeUrl\`, and \`outputAttr\`).
3. It resolves \`inputs.<inputName>.packages.<system>.<outputAttr>\` (falling back to \`default\`) and includes that derivation in \`environment.systemPackages\`.
4. It runs \`darwin-rebuild switch\`, linking every \`.app\` bundle found in \`$out/Applications/\` into \`/Applications/Nix Apps/\`.
5. If the build fails or the user cancels Touch ID, Nix App Store automatically restores the previous \`apps.json\` and \`flake.nix\`.

Minimal \`flake.nix\` example for a macOS \`.app\` bundle:

\`\`\`nix
${FLAKE_APP_SNIPPET}
\`\`\`

Checklist for your flake:
- Support \`aarch64-darwin\` (Apple Silicon) and, if applicable, \`x86_64-darwin\` (Intel).
- Place the app bundle at \`$out/Applications/<AppName>.app\`.
- Expose the package at \`packages.<system>.default\` or specify a named output via \`pkg=<attr>\`.
- Keep the repository publicly reachable over one of the allowed flake URL schemes (\`github:\`, \`gitlab:\`, \`sourcehut:\`, \`https://\`, \`git+https://\`).

---

## 3. Add the "Install with Nix App Store" Button

### Plain HTML

\`\`\`html
${HTML_BUTTON_SNIPPET}
\`\`\`

### React / TypeScript Component

\`\`\`tsx
${REACT_BUTTON_SNIPPET}
\`\`\`

### GitHub README Markdown

\`\`\`markdown
${MARKDOWN_BADGE_SNIPPET}
\`\`\`

### Recommended Fallback UX for Visitors Without Nix App Store

Browsers cannot reliably detect whether a custom URL protocol handler is registered. Pair your primary button with a subtle helper line underneath:

- Text: \`Requires Nix App Store for macOS.\`
- Link: \`https://nixappstore.osbyrne.workers.dev/\` (or direct DMG download \`https://nixappstore.osbyrne.workers.dev/download\`).
- Keep your standard \`.dmg\` or Homebrew download option nearby if you support non-Nix users too.

---

## 4. Security Model

- Every \`nix-app-store://install\` link always opens a native confirmation dialog before running any Nix command.
- The dialog clearly distinguishes **"Official nixpkgs Package"** from **"Third-Party Nix Flake"** and displays the exact flake URL, output attribute, and source link.
- Disallowed schemes (such as \`path:\`, \`file://\`, or arbitrary shell characters) are rejected immediately during URL parsing.

---

## 5. Testing Your Integration on macOS

\`\`\`bash
${TEST_PROTOCOL_COMMANDS}
\`\`\`

Verify that:
1. macOS prompts to open **Nix App Store** (or launches it directly if previously allowed).
2. The confirmation sheet displays the right app name, flake URL or nixpkgs attribute, and output attribute.
3. Clicking **Install with Nix App Store** completes \`darwin-rebuild switch\` and installs your \`.app\` into \`/Applications/Nix Apps/\`.
`;

export const LLMS_TXT = `# Nix App Store

> Native macOS App Store for Determinate Nix and nix-darwin. Browse curated Mac apps and nixpkgs, manage apps.json declaratively with rollback, and embed one-click nix-app-store:// install buttons.

## Docs

- [Publish & Embed Guide (Markdown)](https://nixappstore.osbyrne.workers.dev/publish.md): Complete developer and LLM-readable guide to packaging macOS apps as Nix flakes and adding an "Install with Nix App Store" button and nix-app-store:// protocol link.
- [Publish & Embed Guide (HTML)](https://nixappstore.osbyrne.workers.dev/publish): Interactive web tutorial with live nix-app-store:// link generator, validation rules, and copyable HTML/React/Markdown snippets.
- [Demo](https://nixappstore.osbyrne.workers.dev/demo): Silent video demo of installing a macOS app with Nix App Store.
- [Landing Page](https://nixappstore.osbyrne.workers.dev/): Overview, macOS DMG download, native app screenshots, and nix-darwin dotfiles module instructions.
- [Chrome Extension Privacy Policy](https://nixappstore.osbyrne.workers.dev/privacy): Privacy policy for the Nix App Store Chrome Extension.
- [GitHub Repository](https://github.com/osbyrne/nix-app-store): Blood macOS application source, blood/url_scheme.blood protocol parser, and flake.nix.
`;
