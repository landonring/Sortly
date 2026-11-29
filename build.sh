#!/usr/bin/env bash
# Builds Mac Organizer.app, signs it, and produces a universal zip + checksums.
# No .dmg on purpose: a downloaded disk image is quarantined, so Gatekeeper blocks
# it on other Macs. The zip is installed by install.sh, which never gets that flag.
#
#   ./build.sh                  # normal build
#   VERSION=1.1.0 ./build.sh    # version bump
#   NOTARY_PROFILE=xyz ./build.sh   # also notarize (needs a paid Developer ID)
set -euo pipefail
cd "$(dirname "$0")"

APP_NAME="Mac Organizer"
EXECUTABLE="MacOrganizer"
BUNDLE_ID="com.landonring.macorganizer"
VERSION="${VERSION:-1.1.0}"
BUILD_NUMBER="${BUILD_NUMBER:-$(date +%Y%m%d%H%M)}"
DIST="dist"
RESOURCES="Sources/MacOrganizer/Resources"
APP="$DIST/$APP_NAME.app"
ZIP="$DIST/MacOrganizer-$VERSION.zip"

step() { printf '\033[1;34m▸\033[0m %s\n' "$*"; }
note() { printf '  %s\n' "$*"; }

mkdir -p "$DIST"

step "Compiling (release, universal)"
# SwiftPM's multi-arch flag breaks on a project path containing a space, so build
# each slice separately and merge them with lipo. Intel + Apple Silicon in one app.
ARM_BIN=""
X86_BIN=""
if swift build -c release --arch arm64 --scratch-path .build/arm64 >/tmp/mo-build-arm64.log 2>&1; then
  ARM_BIN=".build/arm64/release/$EXECUTABLE"
fi
if swift build -c release --arch x86_64 --scratch-path .build/x86_64 >/tmp/mo-build-x86.log 2>&1; then
  X86_BIN=".build/x86_64/release/$EXECUTABLE"
fi

BIN=""
if [[ -n "$ARM_BIN" && -n "$X86_BIN" ]]; then
  lipo -create "$ARM_BIN" "$X86_BIN" -output "$DIST/$EXECUTABLE"
  BIN="$DIST/$EXECUTABLE"
  note "architectures: $(lipo -archs "$BIN")"
else
  note "cross-compile unavailable — building for this Mac only"
  swift build -c release
  BIN_DIR="$(swift build -c release --show-bin-path)"
  BIN="$BIN_DIR/$EXECUTABLE"
  note "architectures: $(lipo -archs "$BIN" 2>/dev/null || echo unknown)"
fi
[[ -x "$BIN" ]] || { echo "error: missing binary (arm64 log: /tmp/mo-build-arm64.log, x86 log: /tmp/mo-build-x86.log)"; exit 1; }

step "Building icon"
PNG="$RESOURCES/icon-1024.png"
ICNS="$RESOURCES/AppIcon.icns"
if [[ ! -f "$PNG" || "${REGEN_ICON:-0}" == "1" ]]; then
  mkdir -p "$RESOURCES"
  ICON_SWIFT="$(mktemp -d)/GenerateIcon.swift"
  cat > "$ICON_SWIFT" <<'SWIFT'
import AppKit
import ImageIO

let outPath = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon-1024.png"
let dimension = 1024
guard let space = CGColorSpace(name: CGColorSpace.sRGB),
      let ctx = CGContext(data: nil, width: dimension, height: dimension,
                          bitsPerComponent: 8, bytesPerRow: 0, space: space,
                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
    exit(1)
}
ctx.setAllowsAntialiasing(true)
ctx.interpolationQuality = .high

let inset: CGFloat = 78
let bounds = CGRect(x: inset, y: inset,
                    width: CGFloat(dimension) - inset * 2,
                    height: CGFloat(dimension) - inset * 2)
let radius = bounds.width * 0.2237
let body = CGPath(roundedRect: bounds, cornerWidth: radius, cornerHeight: radius, transform: nil)

// Shadow beneath the plate
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -16), blur: 46,
              color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.38))
ctx.addPath(body)
ctx.setFillColor(CGColor(red: 0.33, green: 0.30, blue: 0.70, alpha: 1))
ctx.fillPath()
ctx.restoreGState()

ctx.saveGState()
ctx.addPath(body)
ctx.clip()

let baseColors = [
    CGColor(red: 0.42, green: 0.52, blue: 1.00, alpha: 1),
    CGColor(red: 0.60, green: 0.34, blue: 0.99, alpha: 1)
] as CFArray
if let gradient = CGGradient(colorsSpace: space, colors: baseColors, locations: [0, 1]) {
    ctx.drawLinearGradient(gradient,
                           start: CGPoint(x: bounds.minX, y: bounds.maxY),
                           end: CGPoint(x: bounds.maxX, y: bounds.minY),
                           options: [])
}

let highlightColors = [
    CGColor(red: 1, green: 1, blue: 1, alpha: 0.30),
    CGColor(red: 1, green: 1, blue: 1, alpha: 0.00)
] as CFArray
if let highlight = CGGradient(colorsSpace: space, colors: highlightColors, locations: [0, 1]) {
    ctx.drawLinearGradient(highlight,
                           start: CGPoint(x: bounds.midX, y: bounds.maxY),
                           end: CGPoint(x: bounds.midX, y: bounds.midY + 40),
                           options: [])
}

func bar(centerX: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat, alpha: CGFloat) {
    ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: alpha))
    let rect = CGRect(x: centerX - width / 2, y: y, width: width, height: height)
    ctx.addPath(CGPath(roundedRect: rect, cornerWidth: height / 2, cornerHeight: height / 2, transform: nil))
    ctx.fillPath()
}

let cx = bounds.midX
bar(centerX: cx, y: bounds.minY + 186, width: 372, height: 46, alpha: 0.95)
bar(centerX: cx, y: bounds.minY + 254, width: 300, height: 46, alpha: 0.78)
bar(centerX: cx, y: bounds.minY + 322, width: 224, height: 46, alpha: 0.60)

// Down arrow into the stack
ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
let stem = CGRect(x: cx - 26, y: bounds.minY + 428, width: 52, height: 150)
ctx.addPath(CGPath(roundedRect: stem, cornerWidth: 26, cornerHeight: 26, transform: nil))
ctx.fillPath()

let head = CGMutablePath()
head.move(to: CGPoint(x: cx - 82, y: bounds.minY + 452))
head.addLine(to: CGPoint(x: cx + 82, y: bounds.minY + 452))
head.addLine(to: CGPoint(x: cx, y: bounds.minY + 350))
head.closeSubpath()
ctx.addPath(head)
ctx.fillPath()

ctx.restoreGState()

// Inner rim
ctx.saveGState()
ctx.addPath(body)
ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.20))
ctx.setLineWidth(3)
ctx.strokePath()
ctx.restoreGState()

guard let image = ctx.makeImage() else { exit(1) }
guard let destination = CGImageDestinationCreateWithURL(
    URL(fileURLWithPath: outPath) as CFURL, "public.png" as CFString, 1, nil
) else { exit(1) }
CGImageDestinationAddImage(destination, image, nil)
CGImageDestinationFinalize(destination)
SWIFT
  swift "$ICON_SWIFT" "$PNG"
fi

if [[ -f "$PNG" ]]; then
  ICONSET="$(mktemp -d)/AppIcon.iconset"
  mkdir -p "$ICONSET"
  for size in 16 32 128 256 512; do
    sips -z "$size" "$size" "$PNG" --out "$ICONSET/icon_${size}x${size}.png" >/dev/null
    double=$((size * 2))
    sips -z "$double" "$double" "$PNG" --out "$ICONSET/icon_${size}x${size}@2x.png" >/dev/null
  done
  iconutil -c icns "$ICONSET" -o "$ICNS"
  note "icon: $(basename "$ICNS")"
fi

step "Assembling $APP_NAME.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/$EXECUTABLE"
[[ "$BIN" == "$DIST/$EXECUTABLE" ]] && rm -f "$DIST/$EXECUTABLE"
cp "$RESOURCES/Info.plist" "$APP/Contents/Info.plist"
[[ -f "$ICNS" ]] && cp "$ICNS" "$APP/Contents/Resources/AppIcon.icns"
printf 'APPL????' > "$APP/Contents/PkgInfo"

plutil -replace CFBundleShortVersionString -string "$VERSION" "$APP/Contents/Info.plist"
plutil -replace CFBundleVersion -string "$BUILD_NUMBER" "$APP/Contents/Info.plist"

step "Signing"
IDENTITIES="$(security find-identity -v -p codesigning 2>/dev/null || true)"
DEV_ID="$(printf '%s\n' "$IDENTITIES" | sed -n 's/.*"\(Developer ID Application: [^"]*\)".*/\1/p' | head -1)"
DEV_CERT="$(printf '%s\n' "$IDENTITIES" | sed -n 's/.*"\(Apple Development: [^"]*\)".*/\1/p' | head -1)"

MODE="adhoc"
SIGN_ID="-"
if [[ -n "$DEV_ID" ]]; then
  MODE="developerid"
  SIGN_ID="$DEV_ID"
elif [[ -n "$DEV_CERT" ]]; then
  MODE="development"
  SIGN_ID="$DEV_CERT"
fi

case "$MODE" in
  developerid)
    note "mode: Developer ID + hardened runtime"
    note "identity: $SIGN_ID"
    codesign --force --sign "$SIGN_ID" --options runtime --timestamp --identifier "$BUNDLE_ID" "$APP"
    ;;
  development)
    note "mode: Apple Development (free account — runs on this Mac, and via terminal install)"
    note "identity: $SIGN_ID"
    codesign --force --sign "$SIGN_ID" --identifier "$BUNDLE_ID" "$APP"
    ;;
  *)
    note "mode: ad-hoc (no signing identities found)"
    codesign --force --sign - --identifier "$BUNDLE_ID" "$APP"
    ;;
esac

codesign --verify --deep --strict "$APP" && note "signature verifies"
if ! spctl -a -vv "$APP" 2>&1 | sed 's/^/  /'; then
  note "Gatekeeper rejection is expected unless the build is notarized."
fi

if [[ "$MODE" == "developerid" && -n "${NOTARY_PROFILE:-}" ]]; then
  step "Notarizing (profile: $NOTARY_PROFILE)"
  NOTARY_ZIP="$(mktemp -d)/notarize.zip"
  ditto -c -k --keepParent "$APP" "$NOTARY_ZIP"
  xcrun notarytool submit "$NOTARY_ZIP" --keychain-profile "$NOTARY_PROFILE" --wait
  xcrun stapler staple "$APP"
  xcrun stapler validate "$APP"
  note "notarized and stapled"
elif [[ "$MODE" == "developerid" ]]; then
  note "Developer ID present but NOTARY_PROFILE is unset — skipping notarization."
  note "Create credentials once: xcrun notarytool store-credentials <profile> --apple-id … --team-id … --password …"
else
  note "Notarization skipped: needs a paid Developer ID certificate."
  note "A terminal install doesn't need it."
fi

step "Packaging"
rm -f "$ZIP"
ditto -c -k --sequesterRsrc --keepParent "$APP" "$ZIP"
note "$ZIP ($(du -h "$ZIP" | cut -f1))"

(
  cd "$DIST"
  shasum -a 256 "$(basename "$ZIP")" > SHA256SUMS
)

step "Done"
note "Version     $VERSION ($BUILD_NUMBER)"
note "Signing     $MODE"
note "App         $APP"
note "Zip         $ZIP"
note "Checksums   $DIST/SHA256SUMS"
echo
echo "Install locally:  ./install.sh \"$ZIP\""
echo "Publish these for the one-line install:"
echo "  install.sh, $(basename "$ZIP"), SHA256SUMS"
