# Nix App Store

The native macOS App Store for **Determinate Nix** and **nix-darwin**.

## Features

- **Idiomatic macOS Bootstrap**: Detects and installs **Determinate Nix** (with `nix.enable = false;` so Determinate manages the Nix daemon cleanly) and bootstraps **nix-darwin** from a self-contained flake at `~/.config/nix-app-store`.
- **Native App Store GUI**: Browse curated macOS apps, run live `nix search` queries across all of `nixpkgs`, launch installed `.app` bundles, and inspect or remove installed apps declaratively.
- **Declarative Manifest (`apps.json`)**: Every install and removal updates `apps.json` (and dynamically locks custom flake inputs in `flake.nix`), with automatic rollback if `darwin-rebuild switch` fails or is canceled at the Touch ID prompt.
- **Background Update Notifications**: Periodically checks your flake in an isolated temporary directory without touching your real `flake.lock`, then sends native macOS notifications with a 1-click **Update All** action.
- **Custom Protocol Handler (`nix-app-store://`)**: Lets app landing pages offer a **"Download with Nix App Store"** button that opens a confirmation sheet in Nix App Store before installing.

The store locks dependencies as the signed-in user before requesting administrator access. Failed installs and removals restore the previous lock alongside the manifest and flake.

When a managed store flake is separate from an existing `/etc/nix-darwin/flake.nix`, the store builds the nix-darwin applications output under `~/Applications/Nix App Store Apps/Applications`. This preserves the system configuration. This mode exposes GUI bundles only and does not add commands to the system path.

## Prebuilt apps & GitHub Releases

Nix App Store is designed to install hash-verified prebuilt binaries without compiling locally:

- **Direct GitHub Releases (no `flake.nix` required)**: Install any Apple Silicon macOS app published on GitHub Releases (`owner/repo` or `nix-app-store://install?github=owner/repo`). Nix App Store selects the Apple Silicon / universal `.zip` or `.dmg` build, verifies its published SHA-256 hash (from GitHub's release asset digest or attached `SHA256SUMS` / `.sha256` checksum files), and installs it declaratively via `pkgs.fetchurl` + `stdenvNoCC` in your managed `flake.nix`.
- **Custom Flake `default-bin`**: For default flake installs, the store prefers `packages.<system>.default-bin` when the publisher provides it (including Nix App Store's own `packages.aarch64-darwin.default-bin` and `default` outputs). Otherwise it uses `default`, which may require compilation on a cache miss. Named outputs are selected exactly. A failed binary download or checksum mismatch fails the installation without retrying from source.

Publishers can expose a `default-bin` derivation using `stdenvNoCC`, a fixed-hash release download and an intact signed bundle under `$out/Applications`. Keep release URLs and hashes pinned per architecture. See [nix/prebuilt.nix](nix/prebuilt.nix) and [MacClean's package](https://github.com/osbyrne/macclean/blob/trunk/packaging/macos/prebuilt.nix).

If you installed Nix App Store from the standalone `.dmg` and later want it managed declaratively by Nix, open **Setup & System** and click **Move to Nix**. It installs the prebuilt `default-bin` bundle via Nix, updates your LaunchAgent if enabled, moves the standalone `.app` to Trash, and relaunches the Nix-managed app.

## Externally Managed Nix Installations

Nix App Store can track Nix installations that live outside its managed flake, without moving them into `apps.json`.

Use **Setup & System → Add External Source** to register one of two source types:

- **Flake Output**: track a `packages.<system>.<name>` output in a local flake. The app evaluates the flake and optionally reads the active version from a profile/out-link.
- **Nix Build Profile**: track a standalone `default.nix` (or a directory containing one), such as a `pkgs.buildEnv` linked into `~/.local/share`.

For example, a profile built by `nix-build ./default.nix -o ~/.local/share/water-tools` can be tracked with:

| Field | Value |
|---|---|
| Source Path | `/Users/you/code/dotfiles/nix/hosts/water/mac/default.nix` |
| Package Attr | `paths` (for a `buildEnv`) |
| Active Profile | `~/.local/share/water-tools` |
| Update Command | optional; leave empty to rebuild and replace the profile |

The active version is read from the profile's top-level Nix store references, while the available version is evaluated from the source. That means an old profile built from an older lockfile correctly shows an update even when the lockfile is already current. External updates appear in the Updates tab, notifications, and update badges.

Sources are stored separately from `apps.json`:

```text
~/.config/nix-app-store/external-sources.json
```

Removing a source only stops tracking it; it does not modify the external installation.

## `nix-app-store://` Protocol Specification

Embed a "Download with Nix App Store" link on any app's landing page:

- **Install from GitHub Releases (no `flake.nix` needed)**:
  ```
  nix-app-store://install?github=owner/repo&name=My%20App
  ```
- **Install a custom flake app**:
  ```
  nix-app-store://install?flake=github:owner/repo#my-app&name=My%20App
  ```
  or with default package output:
  ```
  nix-app-store://install?flake=github:owner/repo&name=My%20App
  ```
- **Install a `nixpkgs` package**:
  ```
  nix-app-store://install?pkg=raycast&name=Raycast
  ```
  or shorthand:
  ```
  nix-app-store://install/raycast
  ```
- **Navigation links**:
  - `nix-app-store://updates`
  - `nix-app-store://installed`
  - `nix-app-store://setup`
  - `nix-app-store://search?q=ghostty`

Every install link is strictly validated and always displays a confirmation dialog showing the exact source before running any Nix command.

## Architecture

Nix App Store splits native UI from cross-platform core logic:

- **Shared headless core (`blood/`, compiled as `nix-app-store-core`)**: owns Nix, `nix-darwin`, and Linux declarative profile operations, manifest and flake generation, GitHub Releases resolution and SHA-256 verification, background update checks, external source tracking, LaunchAgent / systemd timer management, and self-updates. Communicates over single-line NDJSON (`--worker`).
- **Thin native macOS shell (`macos/`, compiled as `NixAppStore`)**: pure SwiftUI + AppKit desktop UI with zero business logic, talking to the sibling `nix-app-store-core` helper bundled inside `Nix App Store.app/Contents/MacOS/`.
- **Thin native Linux shell (`linux/`, GTK4 + libadwaita)**: native GNOME / Adwaita desktop UI (`Adw.NavigationSplitView`, sidebar search, borderless app rows, real cached app icons, tinted `Install` pills) talking to the exact same `nix-app-store-core --worker` binary.

## Running on Linux (GTK4 + libadwaita)

Supports `x86_64-linux` and `aarch64-linux` on NixOS and any Linux distro with Nix:

```bash
# Run directly with Nix
nix run github:osbyrne/nix-app-store

# Or build the GTK4 + libadwaita package + Blood core locally
nix build .#default
./result/bin/nix-app-store
```

On Linux, Nix App Store manages apps declaratively in `~/.config/nix-app-store/flake.nix` (`pkgs.buildEnv`), links the active profile to `~/.local/share/nix-app-store/profile`, syncs `.desktop` launchers into `~/.local/share/applications/`, and uses a `systemd --user` timer for background update notifications.

## Building & Testing

Requires an Apple Silicon Mac (`aarch64-darwin`) running macOS 15 or later.

```bash
# Type-check Blood core + SwiftUI shell and run Blood core unit tests
./scripts/blood.sh check
./scripts/blood.sh test

# Build and run the native macOS .app bundle locally
./scripts/blood.sh run

# Build the signed macOS .app bundle with Nix (prebuilt default-bin or from source)
nix build
nix build .#nix-app-store
```

You can test the `nix-app-store://` protocol directly from Terminal:

```bash
./result/bin/nix-app-store --open-url "nix-app-store://install?pkg=raycast&name=Raycast"
```

## Using with an Existing `nix-darwin` Dotfiles Flake

```nix
{
  inputs = {
    nix-app-store.url = "github:osbyrne/nix-app-store";
  };

  outputs = { self, nix-darwin, nix-app-store, ... }: {
    darwinConfigurations."my-mac" = nix-darwin.lib.darwinSystem {
      modules = [
        nix-app-store.darwinModules.default
        {
          services.nix-app-store = {
            enable = true;
            flakePath = "/Users/you/dotfiles";
            hostName = "my-mac";
            # Optional: automatically include nixpkgs apps managed by Nix App Store
            manifestFile = ./apps.json;
          };
        }
      ];
    };
  };
}
```

### Release signing

The release workflow signs the final Apple Silicon (`macos-arm64`) DMG and ZIP using the repository’s `MAC_APP_UPDATE_KEY` secret and publishes the detached `.sig` files. The updater trusts the Ed25519 public key copied from `update-ed25519.pub` into the installed app. Builds predating that key need a one-time manual upgrade.

For notarized builds, configure `APPLE_CERTIFICATE_BASE64`, `APPLE_CERTIFICATE_PASSWORD`, `APPLE_ID`, `APPLE_TEAM_ID` and `APPLE_APP_PASSWORD`. With all five absent, CI uses ad hoc macOS code signing. Partial configuration fails the build. Apple’s first-launch policy applies independently of Ed25519 verification.

For local packaging, run `APPLE_SIGNING_IDENTITY=- ./scripts/package-app.sh` for an ad hoc build. To notarize, install a Developer ID Application certificate with its private key, run `xcrun notarytool store-credentials nix-app-store` and run `./scripts/package-app.sh`. The separate Ed25519 signing step runs in the release workflow after packaging.

### Updating the store itself

Open Updates to check the store separately from packages. A standalone app checks the latest stable GitHub release. **Update and restart** verifies the SHA-256 digest and Ed25519 signature before mounting the disk image, then checks app identity, version and macOS code integrity before replacing the bundle. The enclosing folder must be writable. A Nix-managed app offers **Update via Nix** for its matching active flake input. Reopen it from Nix Apps after the switch. Other Nix profiles remain under their own package manager.

`flake.lock` pins the [mac-app-updater](https://github.com/osbyrne/mac-app-updater) revision used by both `nix build` and `scripts/blood.sh` / `scripts/package-app.sh`. The app loads the bundled `libmac_app_updater.dylib` from `Contents/Frameworks/` via its macOS FFI bridge.
