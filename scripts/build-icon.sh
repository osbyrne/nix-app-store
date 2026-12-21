#!/bin/zsh
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
RESOURCES_DIR="$ROOT_DIR/Resources"
ICON_BUNDLE="$RESOURCES_DIR/AppIcon.icon"
TMP_PLIST="$(mktemp -t AppIcon-partial.XXXXXX.plist)"
trap 'rm -f "$TMP_PLIST"' EXIT

rm -rf "$ICON_BUNDLE"
mkdir -p "$ICON_BUNDLE/Assets"

xcrun swift - "$ICON_BUNDLE/Assets/nix.png" <<'SWIFT'
import AppKit

let outPath = CommandLine.arguments[1]
let px = 1024
let s = CGFloat(px)
let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px,
    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
)!

let ctx = NSGraphicsContext(bitmapImageRep: rep)!.cgContext
ctx.setAllowsAntialiasing(true)
ctx.setShouldAntialias(true)

let accent = NSColor.controlAccentColor.usingColorSpace(.sRGB) ?? NSColor.systemBlue
ctx.setFillColor(accent.cgColor)

// Exact Nix snowflake lambda arm geometry in 535 x 464 space (center 267.5, 231.7)
let srcW: CGFloat = 535.0
let cx: CGFloat = 267.5
let cy: CGFloat = 231.7

let armVerts: [(CGFloat, CGFloat)] = [
    (133.251, 0.000),
    (163.899, 0.000),
    (213.556, 86.008),
    (284.487, 86.008),
    (314.758, 138.439),
    (53.276, 138.439),
    (83.547, 86.008),
    (153.068, 86.008),
    (118.331, 25.842)
]

let targetWidth: CGFloat = s * 0.60
let scale = targetWidth / srcW

ctx.translateBy(x: s / 2.0, y: s / 2.0)
ctx.scaleBy(x: scale, y: -scale)

for k in 0..<6 {
    ctx.saveGState()
    ctx.rotate(by: CGFloat(k) * .pi / 3.0)
    let path = CGMutablePath()
    path.move(to: CGPoint(x: armVerts[0].0 - cx, y: armVerts[0].1 - cy))
    for v in armVerts.dropFirst() {
        path.addLine(to: CGPoint(x: v.0 - cx, y: v.1 - cy))
    }
    path.closeSubpath()
    ctx.addPath(path)
    ctx.fillPath()
    ctx.restoreGState()
}

try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: outPath))
SWIFT

cat > "$ICON_BUNDLE/icon.json" <<'JSON'
{
  "fill": {
    "automatic-gradient": "srgb:1.00000,1.00000,1.00000,1.00000"
  },
  "groups": [
    {
      "layers": [
        {
          "glass": true,
          "image-name": "nix.png",
          "name": "nix"
        }
      ],
      "shadow": {
        "kind": "neutral",
        "opacity": 0.35
      },
      "translucency": {
        "enabled": true,
        "value": 0.4
      }
    }
  ],
  "supported-platforms": {
    "squares": "shared"
  }
}
JSON

xcrun actool "$ICON_BUNDLE" \
  --compile "$RESOURCES_DIR" \
  --platform macosx \
  --minimum-deployment-target 13.0 \
  --target-device mac \
  --app-icon AppIcon \
  --output-partial-info-plist "$TMP_PLIST" >/dev/null

echo "Compiled $ICON_BUNDLE -> $RESOURCES_DIR/Assets.car and $RESOURCES_DIR/AppIcon.icns"
