#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

APP_NAME="Clippy"
BUNDLE_ID="com.samaysalunke.clippy"
VERSION="${CLIPPY_VERSION:-2.3.0}"
BUILD_NUMBER="${CLIPPY_BUILD_NUMBER:-11}"
GITHUB_REPO="${CLIPPY_GITHUB_REPO:-samaysalunke/clippy}"
SIGN_IDENTITY="${CLIPPY_SIGN_IDENTITY:--}"
BUILD_DIR="$ROOT_DIR/build"
APP_BUNDLE="$BUILD_DIR/$APP_NAME.app"
CONTENTS_DIR="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"
ICONSET_DIR="$BUILD_DIR/AppIcon.iconset"

echo "==> Building release binary..."
# Allow callers in nested sandboxes to pass extra swift flags (empty by default).
# shellcheck disable=SC2086
swift build -c release ${SWIFT_BUILD_EXTRA_FLAGS:-}

# shellcheck disable=SC2086
BIN_PATH="$(swift build -c release ${SWIFT_BUILD_EXTRA_FLAGS:-} --show-bin-path)/$APP_NAME"
if [[ ! -f "$BIN_PATH" ]]; then
    echo "Error: expected binary at $BIN_PATH" >&2
    exit 1
fi

echo "==> Assembling $APP_BUNDLE..."
rm -rf "$APP_BUNDLE" "$ICONSET_DIR"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

cp "$BIN_PATH" "$MACOS_DIR/$APP_NAME"
chmod +x "$MACOS_DIR/$APP_NAME"

echo "==> Generating AppIcon.icns..."
swift "$ROOT_DIR/scripts/generate-icon.swift" "$ICONSET_DIR"
if ! iconutil -c icns "$ICONSET_DIR" -o "$RESOURCES_DIR/AppIcon.icns" 2>/dev/null; then
    sips -s format icns "$ICONSET_DIR/icon_512x512@2x.png" --out "$RESOURCES_DIR/AppIcon.icns" >/dev/null
fi
rm -rf "$ICONSET_DIR"

echo "==> Writing Info.plist..."
cat > "$CONTENTS_DIR/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleExecutable</key>
    <string>${APP_NAME}</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>${BUNDLE_ID}</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>${APP_NAME}</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>${VERSION}</string>
    <key>CFBundleVersion</key>
    <string>${BUILD_NUMBER}</string>
    <key>ClippyGitHubRepo</key>
    <string>${GITHUB_REPO}</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSCalendarsUsageDescription</key>
    <string>Clippy checks your upcoming calendar events to whisper meeting reminders and 1-click join links.</string>
    <key>NSCalendarsFullAccessUsageDescription</key>
    <string>Clippy checks your upcoming calendar events to whisper meeting reminders and 1-click join links.</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
</dict>
</plist>
EOF

plutil -lint "$CONTENTS_DIR/Info.plist" >/dev/null

if [[ "$SIGN_IDENTITY" == "-" ]]; then
    echo "==> Ad-hoc code signing..."
    codesign --force --deep --sign - "$APP_BUNDLE"
elif [[ "$SIGN_IDENTITY" == "Developer ID"* ]]; then
    echo "==> Code signing with Developer ID ($SIGN_IDENTITY)..."
    codesign --force --deep --options runtime --timestamp \
        --entitlements "$ROOT_DIR/scripts/Clippy.entitlements" --sign "$SIGN_IDENTITY" "$APP_BUNDLE"
else
    echo "==> Code signing with identity ($SIGN_IDENTITY)..."
    codesign --force --deep --sign "$SIGN_IDENTITY" "$APP_BUNDLE"
fi
codesign --verify --deep --strict "$APP_BUNDLE"

echo "==> Done! Launch with:"
echo "    open \"$APP_BUNDLE\""
