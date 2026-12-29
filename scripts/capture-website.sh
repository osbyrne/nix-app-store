#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
command -v cwebp >/dev/null || { echo "Install webp for cwebp" >&2; exit 1; }
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
swiftc -D WEBSITE_CAPTURE -parse-as-library -whole-module-optimization \
  macos/*.swift scripts/WebsitePreview.swift -o "$tmp/StorePreview"
"$tmp/StorePreview" "$tmp"
for theme in light dark; do
  cwebp -quiet -q 92 "$tmp/$theme.png" -o "$tmp/store-$theme.webp"
  test "$(wc -c < "$tmp/store-$theme.webp")" -gt 10000
done
if cmp -s "$tmp/store-light.webp" "$tmp/store-dark.webp"; then
  echo "Preview appearances are identical" >&2
  exit 1
fi
cp "$tmp"/store-*.webp web/public/
