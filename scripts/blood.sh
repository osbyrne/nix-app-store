#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
root=$PWD
version=0.0.22

if [ "$(uname -sm)" != "Darwin arm64" ]; then
  echo "The Blood desktop build currently targets Apple Silicon macOS." >&2
  exit 1
fi

# Prefer the Nix-pinned `blood` already on PATH (provided by `devShells.default` / direnv).
blood_bin=$(command -v blood 2>/dev/null || true)
if [ -z "$blood_bin" ] && command -v nix >/dev/null 2>&1; then
  blood_pkg=$(nix build --no-link --print-out-paths "path:$root#blood" 2>/dev/null || true)
  if [ -n "$blood_pkg" ] && [ -x "$blood_pkg/bin/blood" ]; then
    blood_bin="$blood_pkg/bin/blood"
  fi
fi
if [ -z "$blood_bin" ]; then
  sdk="$root/target/blood-$version"
  if [ ! -x "$sdk/blood" ]; then
    mkdir -p target
    tmp=$(mktemp -d "$root/target/blood.XXXXXX")
    archive="blood-$version-macos-arm64.tar.gz"
    curl -fsSL "https://github.com/anomalyco/blood/releases/download/v$version/$archive" -o "$tmp/$archive"
    (cd "$tmp" && echo "c25990eff1787df0a1be04a66173f5f46c32d0c9c90766ec3b28a70d6f17d5c4  $archive" | shasum -a 256 -c - && tar -xzf "$archive" && unlink "$archive")
    mv "$tmp" "$sdk"
  fi
  blood_bin="$sdk/blood"
fi

# Preserve cargo path before prioritizing Apple's /usr/bin clang.
cargo_bin=$(command -v cargo 2>/dev/null || true)

unset DEVELOPER_DIR SDKROOT CPATH C_INCLUDE_PATH CPLUS_INCLUDE_PATH OBJC_INCLUDE_PATH LIBRARY_PATH NIX_CFLAGS_COMPILE NIX_LDFLAGS MACOSX_DEPLOYMENT_TARGET CC CXX
export PATH="$(dirname "$blood_bin"):/usr/bin:/bin:/usr/sbin:/sbin:$PATH"
export BLOOD_CC=/usr/bin/clang
export SDKROOT=$(/usr/bin/xcrun --sdk macosx --show-sdk-path)

if [ -f "$root/blood/package.lock" ]; then
  (cd "$root/blood" && "$blood_bin" pkg fetch)
fi

case "${1:-run}" in
  test)
    cd "$root/blood"
    exec "$blood_bin" test
    ;;
  check)
    (cd "$root/blood" && "$blood_bin" check)
    exec /usr/bin/swiftc \
      -typecheck \
      -parse-as-library \
      -target arm64-apple-macosx15.0 \
      -sdk "$SDKROOT" \
      "$root"/macos/*.swift
    ;;
  lint)
    cd "$root/blood"
    exec "$blood_bin" lint
    ;;
  build|run)
    ;;
  *)
    echo "Usage: scripts/blood.sh [build|run|test|check|lint]" >&2
    exit 1
    ;;
esac

app="$root/target/release/Nix App Store.app"
bin="$app/Contents/MacOS"
fw="$app/Contents/Frameworks"
mkdir -p "$bin" "$fw" "$app/Contents/Resources"
cp "$root/Resources/Info.plist" "$app/Contents/"
if [ -f "$root/Resources/AppIcon.icns" ]; then
  cp "$root/Resources/AppIcon.icns" "$app/Contents/Resources/"
fi
if [ -f "$root/Resources/Assets.car" ]; then
  cp "$root/Resources/Assets.car" "$app/Contents/Resources/"
fi
if [ -f "$root/update-ed25519.pub" ]; then
  cp "$root/update-ed25519.pub" "$app/Contents/Resources/"
fi

# Bundle libmac_app_updater.dylib so standalone GitHub DMG self-updates work.
updater_rev=$(awk '
  /"updater": \{/ { in_upd=1; next }
  in_upd && /"rev":/ { gsub(/.*"rev": "|".*/, ""); print; exit }
' "$root/flake.lock")
updater_dylib="$root/target/libmac_app_updater-${updater_rev:-local}.dylib"
if [ ! -f "$updater_dylib" ] && [ -n "$updater_rev" ] && [ -n "$cargo_bin" ]; then
  updater_src="$root/target/mac-app-updater-$updater_rev"
  if [ ! -f "$updater_src/Cargo.toml" ]; then
    mkdir -p "$root/target"
    tmp_upd=$(mktemp -d "$root/target/updater.XXXXXX")
    curl -fsSL "https://github.com/osbyrne/mac-app-updater/archive/$updater_rev.tar.gz" -o "$tmp_upd/updater.tar.gz"
    tar -xzf "$tmp_upd/updater.tar.gz" -C "$tmp_upd"
    rm -f "$tmp_upd/updater.tar.gz"
    mv "$tmp_upd/mac-app-updater-$updater_rev" "$updater_src"
    rmdir "$tmp_upd"
  fi
  (cd "$updater_src" && PATH="$(dirname "$cargo_bin"):$PATH" "$cargo_bin" build --locked --release --lib --target-dir "$root/target/mac-app-updater-build")
  if [ -f "$root/target/mac-app-updater-build/release/libmac_app_updater.dylib" ]; then
    cp "$root/target/mac-app-updater-build/release/libmac_app_updater.dylib" "$updater_dylib"
  fi
fi
if [ -f "$updater_dylib" ]; then
  cp "$updater_dylib" "$fw/libmac_app_updater.dylib"
  chmod u+w "$fw/libmac_app_updater.dylib"
  iconv_upd=$(otool -L "$fw/libmac_app_updater.dylib" | awk '/nix\/store.*libiconv\.2\.dylib/ {print $1}')
  if [ -n "$iconv_upd" ]; then
    install_name_tool -change "$iconv_upd" /usr/lib/libiconv.2.dylib "$fw/libmac_app_updater.dylib"
  fi
  codesign --force --sign - "$fw/libmac_app_updater.dylib"
fi

(cd "$root/blood" && "$blood_bin" build -o "$bin/nix-app-store-core")

/usr/bin/swiftc \
  -O \
  -whole-module-optimization \
  -parse-as-library \
  -target arm64-apple-macosx15.0 \
  -sdk "$SDKROOT" \
  -framework SwiftUI \
  -framework AppKit \
  -framework UserNotifications \
  -framework Foundation \
  "$root"/macos/*.swift \
  -o "$bin/NixAppStore"

for target_bin in "$bin/nix-app-store-core" "$bin/NixAppStore"; do
  iconv=$(otool -L "$target_bin" | awk '/nix\/store.*libiconv\.2\.dylib/ {print $1}')
  if [ -n "$iconv" ]; then
    install_name_tool -change "$iconv" /usr/lib/libiconv.2.dylib "$target_bin"
  fi
done

codesign --force --sign - "$bin/nix-app-store-core"
codesign --force --sign - "$bin/NixAppStore"
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"

if [ "${1:-run}" = run ]; then
  exec "$bin/NixAppStore"
fi
