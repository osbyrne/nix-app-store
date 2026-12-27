#!/bin/zsh
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="Nix App Store"
EXEC_NAME="NixAppStore"
ARTIFACT_PREFIX="NixAppStore"

VERSION="${1:-}"
OUT_DIR="${2:-$ROOT_DIR/dist}"

if [[ -z "$VERSION" ]]; then
  VERSION="$(tr -d '[:space:]' < "$ROOT_DIR/versionnumber.txt")"
fi
VERSION="${VERSION#v}"

PROFILE="${NOTARY_PROFILE:-nix-app-store}"
IDENTITY="${APPLE_SIGNING_IDENTITY:-Developer ID Application}"
notary_args=(--keychain-profile "$PROFILE")
if [[ -n "${NOTARY_KEYCHAIN:-}" ]]; then
  notary_args+=(--keychain "$NOTARY_KEYCHAIN")
fi

notarize() {
  local result
  result="$(xcrun notarytool submit "$1" "${notary_args[@]}" --wait --output-format json)"
  echo "$result"
  [[ "$(printf '%s' "$result" | plutil -extract status raw -)" == Accepted ]] || return 1
  xcrun stapler staple "$2"
  xcrun stapler validate "$2"
}

if [[ "$IDENTITY" != "-" ]] && ! security find-identity -v -p codesigning | grep -F 'Developer ID Application:' >/dev/null; then
  echo "A Developer ID Application certificate and private key are required." >&2
  exit 1
fi

echo "==> Building $APP_NAME $VERSION (macos-arm64)..."
cd "$ROOT_DIR"
"$ROOT_DIR/scripts/blood.sh" build

BUILT_APP="$ROOT_DIR/target/release/$APP_NAME.app"
BINARY_PATH="$BUILT_APP/Contents/MacOS/$EXEC_NAME"
CORE_PATH="$BUILT_APP/Contents/MacOS/nix-app-store-core"
UPDATER_DYLIB="$BUILT_APP/Contents/Frameworks/libmac_app_updater.dylib"

if [[ ! -f "$BINARY_PATH" ]]; then
  echo "Error: expected binary not found at $BINARY_PATH" >&2
  exit 1
fi
if [[ ! -f "$CORE_PATH" ]]; then
  echo "Error: expected Blood core binary not found at $CORE_PATH" >&2
  exit 1
fi
if [[ ! -f "$UPDATER_DYLIB" ]]; then
  echo "Error: expected updater library not found at $UPDATER_DYLIB (ensure cargo is installed)" >&2
  exit 1
fi
if otool -L "$BINARY_PATH" "$CORE_PATH" "$UPDATER_DYLIB" | grep -q '/nix/store/'; then
  echo "Error: release binary links against /nix/store/:" >&2
  otool -L "$BINARY_PATH" "$CORE_PATH" "$UPDATER_DYLIB" >&2
  exit 1
fi

rm -rf "$OUT_DIR"
mkdir -p "$OUT_DIR"

APP_DIR="$OUT_DIR/$APP_NAME.app"
cp -R "$BUILT_APP" "$APP_DIR"

/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" "$APP_DIR/Contents/Info.plist"
printf '%s\n' "$VERSION" > "$APP_DIR/Contents/Resources/versionnumber.txt"
if [[ -n "${BUILD_NUMBER:-}" ]]; then
  /usr/libexec/PlistBuddy -c "Set :CFBundleVersion $BUILD_NUMBER" "$APP_DIR/Contents/Info.plist"
fi

sign_args=(--force --sign "$IDENTITY")
if [[ "$IDENTITY" != "-" ]]; then
  sign_args+=(--options runtime --timestamp)
fi
codesign "${sign_args[@]}" "$APP_DIR/Contents/Frameworks/libmac_app_updater.dylib"
codesign "${sign_args[@]}" "$APP_DIR/Contents/MacOS/nix-app-store-core"
codesign "${sign_args[@]}" "$APP_DIR/Contents/MacOS/$EXEC_NAME"
codesign "${sign_args[@]}" "$APP_DIR"
codesign --verify --deep --strict "$APP_DIR"
file "$APP_DIR/Contents/MacOS/$EXEC_NAME" "$APP_DIR/Contents/MacOS/nix-app-store-core"

ZIP_PATH="$OUT_DIR/${ARTIFACT_PREFIX}-${VERSION}-macos-arm64.zip"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/nix-app-store.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
if [[ "$IDENTITY" != "-" ]]; then
  codesign --verify --deep --strict -R='anchor apple generic and certificate leaf[field.1.2.840.113635.100.6.1.13] exists' "$APP_DIR"
  ditto -c -k --sequesterRsrc --keepParent "$APP_DIR" "$WORK/submission.zip"
  notarize "$WORK/submission.zip" "$APP_DIR"
  spctl --assess --type execute --verbose=4 "$APP_DIR"
fi

echo "==> Creating $ZIP_PATH..."
ditto -c -k --sequesterRsrc --keepParent "$APP_DIR" "$ZIP_PATH"

DMG_STAGING="$WORK/image"
mkdir "$DMG_STAGING"
cp -R "$APP_DIR" "$DMG_STAGING/"
ln -s /Applications "$DMG_STAGING/Applications"

DMG_PATH="$OUT_DIR/${ARTIFACT_PREFIX}-${VERSION}-macos-arm64.dmg"
echo "==> Creating $DMG_PATH..."
hdiutil create \
  -volname "$APP_NAME" \
  -srcfolder "$DMG_STAGING" \
  -ov \
  -format UDZO \
  "$DMG_PATH" >/dev/null

if [[ "$IDENTITY" != "-" ]]; then
  codesign --force --timestamp --sign "$IDENTITY" "$DMG_PATH"
  notarize "$DMG_PATH" "$DMG_PATH"
  codesign --verify --strict "$DMG_PATH"
  spctl --assess --type open --context context:primary-signature --verbose=4 "$DMG_PATH"
fi

echo "==> Generating SHA256SUMS.txt..."
(
  cd "$OUT_DIR"
  shasum -a 256 "$(basename "$ZIP_PATH")" "$(basename "$DMG_PATH")" > SHA256SUMS.txt
)

rm -rf "$APP_DIR"

echo "==> Release artifacts ready in $OUT_DIR:"
ls -lh "$OUT_DIR"
cat "$OUT_DIR/SHA256SUMS.txt"
