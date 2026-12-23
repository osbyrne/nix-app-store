#!/bin/zsh
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
revision=$(plutil -extract nodes.updater.locked.rev raw -o - "$root/flake.lock")
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
destination=${1:A}
git -C "$work" init -q
git -C "$work" fetch -q --depth=1 https://github.com/osbyrne/mac-app-updater.git "$revision"
git -C "$work" checkout -q --detach "$revision"
cd "$work"
rustup target add aarch64-apple-darwin x86_64-apple-darwin
export CARGO_TARGET_DIR="$root/.build/updater"
cargo build --locked --release --target aarch64-apple-darwin --target x86_64-apple-darwin
lipo -create "$CARGO_TARGET_DIR"/{aarch64,x86_64}-apple-darwin/release/mac-app-updater -output "$destination"
