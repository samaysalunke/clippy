#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

DIST_DIR="$ROOT_DIR/dist"
BUILD_DIR="$ROOT_DIR/build"
APP_BUNDLE="$BUILD_DIR/Clippy.app"
DMG_STAGING="$BUILD_DIR/dmg-staging"
IPAD_SRC="$ROOT_DIR/iPad/Clippy-iPad.swiftpm"
IPAD_DIST="$DIST_DIR/Clippy-iPad.swiftpm"
TMP_ICONSET="$BUILD_DIR/iPadIcon.iconset"

SKIP_DMG=false
if [[ "${1:-}" == "--skip-dmg" ]]; then
    SKIP_DMG=true
fi

echo "==> 1/4 Building & signing Clippy.app for macOS..."
"$ROOT_DIR/scripts/build-app.sh"

# Notarize when a Developer ID identity and a stored notarytool profile are supplied:
#   CLIPPY_SIGN_IDENTITY="Developer ID Application: …" CLIPPY_NOTARY_PROFILE=clippy ./scripts/package-dist.sh
NOTARY_PROFILE="${CLIPPY_NOTARY_PROFILE:-}"
if [[ -n "$NOTARY_PROFILE" ]]; then
    if [[ "${CLIPPY_SIGN_IDENTITY:-}" != "Developer ID"* ]]; then
        echo "Error: notarization needs CLIPPY_SIGN_IDENTITY set to a Developer ID identity" >&2
        exit 1
    fi
    echo "==> Notarizing Clippy.app..."
    NOTARY_ZIP="$BUILD_DIR/notarize.zip"
    ditto -c -k --keepParent "$APP_BUNDLE" "$NOTARY_ZIP"
    xcrun notarytool submit "$NOTARY_ZIP" --keychain-profile "$NOTARY_PROFILE" --wait
    xcrun stapler staple "$APP_BUNDLE"
    rm -f "$NOTARY_ZIP"
fi

mkdir -p "$DIST_DIR"
rm -rf "$DMG_STAGING" "$DIST_DIR/Clippy-macOS.zip" "$DIST_DIR/Clippy-macOS.zip.sha256" \
       "$IPAD_DIST" "$DIST_DIR/Clippy-iPad.swiftpm.zip" "$TMP_ICONSET"

echo "==> 2/4 Creating macOS ZIP + SHA-256 checksum (dist/Clippy-macOS.zip)..."
ditto -c -k --sequesterRsrc --keepParent "$APP_BUNDLE" "$DIST_DIR/Clippy-macOS.zip"
(cd "$DIST_DIR" && shasum -a 256 "Clippy-macOS.zip" > "Clippy-macOS.zip.sha256")

if [[ "$SKIP_DMG" == "false" ]]; then
    echo "==> 3/4 Creating macOS DMG installer (dist/Clippy-macOS.dmg)..."
    rm -f "$DIST_DIR/Clippy-macOS.dmg"
    mkdir -p "$DMG_STAGING"
    cp -R "$APP_BUNDLE" "$DMG_STAGING/Clippy.app"
    ln -s /Applications "$DMG_STAGING/Applications"
    hdiutil create \
        -volname "Clippy" \
        -srcfolder "$DMG_STAGING" \
        -ov \
        -format UDZO \
        "$DIST_DIR/Clippy-macOS.dmg" >/dev/null
    if [[ -n "$NOTARY_PROFILE" ]]; then
        echo "==> Notarizing DMG..."
        codesign --force --timestamp --sign "$CLIPPY_SIGN_IDENTITY" "$DIST_DIR/Clippy-macOS.dmg"
        xcrun notarytool submit "$DIST_DIR/Clippy-macOS.dmg" --keychain-profile "$NOTARY_PROFILE" --wait
        xcrun stapler staple "$DIST_DIR/Clippy-macOS.dmg"
    fi
    rm -rf "$DMG_STAGING"
else
    echo "==> 3/4 Preparing DMG staging folder ($DMG_STAGING)..."
    mkdir -p "$DMG_STAGING"
    cp -R "$APP_BUNDLE" "$DMG_STAGING/Clippy.app"
    ln -s /Applications "$DMG_STAGING/Applications"
fi

echo "==> 4/4 Syncing & packaging iPad app bundle (dist/Clippy-iPad.swiftpm.zip)..."
mkdir -p "$IPAD_SRC/Core"
cp "$ROOT_DIR/Sources/ClippyCore/"*.swift "$IPAD_SRC/Core/"

swift "$ROOT_DIR/scripts/generate-icon.swift" "$TMP_ICONSET"
cp "$TMP_ICONSET/icon_512x512@2x.png" "$IPAD_SRC/Assets.xcassets/AppIcon.appiconset/AppIcon.png"
rm -rf "$TMP_ICONSET"

# Syntax-check every Swift file in the iPad bundle
for swift_file in "$IPAD_SRC/Core/"*.swift "$IPAD_SRC/iPadUI/"*.swift; do
    swiftc -parse "$swift_file"
done

cp -R "$IPAD_SRC" "$IPAD_DIST"
ditto -c -k --keepParent "$IPAD_DIST" "$DIST_DIR/Clippy-iPad.swiftpm.zip"

cat > "$DIST_DIR/INSTALL.txt" <<'EOF'
Clippy — macOS & iPadOS Distribution Package
============================================

1. Install on macOS (macOS 14+ Apple Silicon)
---------------------------------------------
Option A (Installer): Open Clippy-macOS.dmg and drag Clippy.app into Applications.
Option B (Archive):   Unzip Clippy-macOS.zip and move Clippy.app into Applications.

First launch note (ad-hoc signed build):
If macOS Gatekeeper warns that Clippy is from an unidentified developer, either:
  • Right-click Clippy.app → Open → Open, OR
  • Run in Terminal: xattr -cr /Applications/Clippy.app

Shortcuts on macOS:
  ⌥P   Summon or dismiss Clippy anywhere (customizable in Settings)
  ↵    Save tasks & auto-hide
  ⇧↵   Insert a new line in Quick Add
  ⌘L   Switch to Checklist
  ⌘N   Switch to Quick Add
  ⌘,   Customize Avatar, Color, Shortcut & Settings

2. Run on iPad (iPadOS 17+)
---------------------------
Option A (Direct on iPad — No Xcode required):
  1. AirDrop or share Clippy-iPad.swiftpm.zip to your iPad (Files app).
  2. Tap the zip file on iPad to unzip Clippy-iPad.swiftpm.
  3. Open Clippy-iPad.swiftpm in Apple's free Swift Playgrounds app and press Run
     (or choose App Settings → Install on iPad / App Store Connect).
  4. Use iPad Slide Over to float Clippy alongside any app!

Option B (Xcode / TestFlight / App Store):
  1. Open Clippy-iPad.swiftpm directly in Xcode on any Mac.
  2. Select your Apple Developer Team under Signing & Capabilities.
  3. Run on a connected iPad or Product → Archive for TestFlight distribution.
EOF

echo "==> Packaging complete! Deliverables in $DIST_DIR:"
ls -lh "$DIST_DIR"
