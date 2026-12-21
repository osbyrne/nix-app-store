#!/bin/zsh
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="Nix App Store"
EXEC_NAME="NixAppStore"
ARTIFACT_PREFIX="NixAppStore"

VERSION="${1:-}"
OUT_DIR="${2:-$ROOT_DIR/dist}"

if [[ -z "$VERSION" ]]; then
  VERSION="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$ROOT_DIR/Resources/Info.plist")"
fi
VERSION="${VERSION#v}"

echo "==> Building $APP_NAME $VERSION (universal: arm64 + x86_64)..."
cd "$ROOT_DIR"
swift build -c release --arch arm64 --arch x86_64
BIN_DIR="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)"
BINARY_PATH="$BIN_DIR/$EXEC_NAME"

if [[ ! -f "$BINARY_PATH" ]]; then
  echo "Error: expected binary not found at $BINARY_PATH" >&2
  exit 1
fi

rm -rf "$OUT_DIR"
mkdir -p "$OUT_DIR"

APP_DIR="$OUT_DIR/$APP_NAME.app"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"

cp "$BINARY_PATH" "$APP_DIR/Contents/MacOS/$EXEC_NAME"
cp "$ROOT_DIR/Resources/Info.plist" "$APP_DIR/Contents/Info.plist"
cp "$ROOT_DIR/Resources/Assets.car" "$APP_DIR/Contents/Resources/Assets.car"
cp "$ROOT_DIR/Resources/AppIcon.icns" "$APP_DIR/Contents/Resources/AppIcon.icns"

/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" "$APP_DIR/Contents/Info.plist"
if [[ -n "${BUILD_NUMBER:-}" ]]; then
  /usr/libexec/PlistBuddy -c "Set :CFBundleVersion $BUILD_NUMBER" "$APP_DIR/Contents/Info.plist"
fi

if [[ -n "${APPLE_SIGNING_IDENTITY:-}" ]]; then
  echo "==> Signing $APP_NAME.app with Developer ID..."
  codesign --force --deep --options runtime --timestamp --sign "$APPLE_SIGNING_IDENTITY" "$APP_DIR"
else
  echo "==> Ad-hoc signing $APP_NAME.app..."
  codesign --force --deep --sign - "$APP_DIR"
fi

codesign --verify --deep --strict "$APP_DIR"
file "$APP_DIR/Contents/MacOS/$EXEC_NAME"

ZIP_PATH="$OUT_DIR/${ARTIFACT_PREFIX}-${VERSION}-universal.zip"
echo "==> Creating $ZIP_PATH..."
ditto -c -k --sequesterRsrc --keepParent "$APP_DIR" "$ZIP_PATH"

DMG_STAGING="$(mktemp -d "${TMPDIR:-/tmp}/nix-app-store-dmg.XXXXXX")"
trap 'rm -rf "$DMG_STAGING"' EXIT
cp -R "$APP_DIR" "$DMG_STAGING/"
ln -s /Applications "$DMG_STAGING/Applications"

DMG_PATH="$OUT_DIR/${ARTIFACT_PREFIX}-${VERSION}-universal.dmg"
echo "==> Creating $DMG_PATH..."
hdiutil create \
  -volname "$APP_NAME" \
  -srcfolder "$DMG_STAGING" \
  -ov \
  -format UDZO \
  "$DMG_PATH" >/dev/null

echo "==> Generating SHA256SUMS.txt..."
(
  cd "$OUT_DIR"
  shasum -a 256 "$(basename "$ZIP_PATH")" "$(basename "$DMG_PATH")" > SHA256SUMS.txt
)

rm -rf "$APP_DIR"

echo "==> Release artifacts ready in $OUT_DIR:"
ls -lh "$OUT_DIR"
cat "$OUT_DIR/SHA256SUMS.txt"
