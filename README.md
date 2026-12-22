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

## Prebuilt apps

For default flake installs, the store prefers `packages.<system>.default-bin` when the publisher provides it. Otherwise it uses `default`, which may require compilation on a cache miss. Named outputs are selected exactly. A failed binary download or checksum mismatch fails the installation without retrying from source.

Publishers can expose a `default-bin` derivation using `stdenvNoCC`, a fixed-hash release download and an intact signed bundle under `$out/Applications`. Keep release URLs and hashes pinned per architecture. See [MacClean's package](https://github.com/osbyrne/macclean/blob/trunk/packaging/macos/prebuilt.nix).

## `nix-app-store://` Protocol Specification

Embed a "Download with Nix App Store" link on any app's landing page:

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

## Building & Testing

```bash
# Run unit tests
swift test

# Build with SwiftPM
swift build

# Build the signed macOS .app bundle with Nix
nix build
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
