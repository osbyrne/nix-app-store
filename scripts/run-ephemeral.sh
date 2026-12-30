#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

# Launch the app against throwaway HOME/config/cache so UI testing never
# touches the real ~/.config/nix-app-store or check cache.
#
# Usage:
#   ./scripts/run-ephemeral.sh [--seed] [--no-build]
#
#   --seed      Copy your existing config and cached check result into the
#               ephemeral HOME so the UI shows realistic installed apps/updates.
#   --no-build  Skip rebuilding; use the existing app bundle in target/release.

seed=0
build=1
for arg in "$@"; do
  case "$arg" in
    --seed) seed=1 ;;
    --no-build) build=0 ;;
    -h|--help)
      sed -n '5,13p' "$0" | sed 's/^# \{0,1\}//'
      exit 0
      ;;
    *)
      echo "Unknown option: $arg" >&2
      exit 2
      ;;
  esac
done

app_dir="target/release/Nix App Store.app"
app="$app_dir/Contents/MacOS/NixAppStore"
core="$app_dir/Contents/MacOS/nix-app-store-core"

if [ "$build" = 1 ] || [ ! -x "$app" ] || [ ! -x "$core" ]; then
  ./scripts/blood.sh build
fi

ephemeral_home=$(mktemp -d "${TMPDIR:-/tmp}/nix-app-store-ephemeral.XXXXXX")
cleanup() {
  rm -rf "$ephemeral_home"
}
trap cleanup EXIT INT TERM

ephemeral_config="$ephemeral_home/.config/nix-app-store"
mkdir -p "$ephemeral_config"

if [ "$seed" = 1 ]; then
  if [ -d "$HOME/.config/nix-app-store" ]; then
    cp -R "$HOME/.config/nix-app-store/." "$ephemeral_config/"
  fi
  if [ -d "$HOME/Library/Caches/NixAppStore" ]; then
    mkdir -p "$ephemeral_home/Library/Caches/NixAppStore"
    cp -R "$HOME/Library/Caches/NixAppStore/." "$ephemeral_home/Library/Caches/NixAppStore/"
  fi
fi

echo "Launching with ephemeral HOME: $ephemeral_home"
HOME="$ephemeral_home" \
NIX_APP_STORE_FLAKE_PATH="$ephemeral_config" \
"$app"
