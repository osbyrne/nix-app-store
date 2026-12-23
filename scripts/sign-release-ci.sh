#!/bin/bash
set -euo pipefail

if [[ -z "${APPLE_CERTIFICATE_BASE64:-}${APPLE_CERTIFICATE_PASSWORD:-}${APPLE_ID:-}${APPLE_TEAM_ID:-}${APPLE_APP_PASSWORD:-}" ]]; then
  echo "No Apple credentials configured. Packaging an ad hoc build for Ed25519 signing."
  APPLE_SIGNING_IDENTITY=- exec ./scripts/package-app.sh "$VERSION" dist
fi

: "${APPLE_CERTIFICATE_BASE64:?}" "${APPLE_CERTIFICATE_PASSWORD:?}"
: "${APPLE_ID:?}" "${APPLE_TEAM_ID:?}" "${APPLE_APP_PASSWORD:?}"
work=$(mktemp -d)
export NOTARY_KEYCHAIN="$work/signing.keychain-db"
password=$(openssl rand -hex 32)
trap 'security delete-keychain "$NOTARY_KEYCHAIN" || true; rm -rf "$work"' EXIT
security create-keychain -p "$password" "$NOTARY_KEYCHAIN"
security set-keychain-settings -lut 7200 "$NOTARY_KEYCHAIN"
security unlock-keychain -p "$password" "$NOTARY_KEYCHAIN"
security list-keychains -d user -s "$NOTARY_KEYCHAIN" "$HOME/Library/Keychains/login.keychain-db"
printf '%s' "$APPLE_CERTIFICATE_BASE64" | base64 -D > "$work/signing.p12"
security import "$work/signing.p12" -k "$NOTARY_KEYCHAIN" -P "$APPLE_CERTIFICATE_PASSWORD" -T /usr/bin/codesign
security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$password" "$NOTARY_KEYCHAIN" >/dev/null
xcrun notarytool store-credentials nix-app-store --keychain "$NOTARY_KEYCHAIN" \
  --apple-id "$APPLE_ID" --team-id "$APPLE_TEAM_ID" --password "$APPLE_APP_PASSWORD"
unset APPLE_CERTIFICATE_BASE64 APPLE_CERTIFICATE_PASSWORD APPLE_APP_PASSWORD
./scripts/package-app.sh "$VERSION" dist
