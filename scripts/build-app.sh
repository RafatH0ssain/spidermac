#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_NAME="SpiderMac"
BUNDLE_ID="com.rafathossain.spidermac"
DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/$APP_NAME.app"
VERSION="$(cat "$ROOT_DIR/VERSION")"

echo "Building release binary..."
swift build -c release ${SWIFTPM_FLAGS:-} --package-path "$ROOT_DIR"
BIN_DIR="$(swift build -c release ${SWIFTPM_FLAGS:-} --package-path "$ROOT_DIR" --show-bin-path)"
BIN_PATH="$BIN_DIR/spidermac"
if [[ ! -f "$BIN_PATH" ]]; then
  echo "Error: release binary not found at $BIN_PATH" >&2
  exit 1
fi

echo "Packaging $APP_BUNDLE..."
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources"

cp "$BIN_PATH" "$APP_BUNDLE/Contents/MacOS/spidermac"
chmod +x "$APP_BUNDLE/Contents/MacOS/spidermac"

# Draw the icon at build time
ICONSET_TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$ICONSET_TMP_DIR"' EXIT
ICONSET_DIR="$ICONSET_TMP_DIR/SpiderMac.iconset"
if command -v iconutil >/dev/null 2>&1 && swift "$ROOT_DIR/scripts/make-icon.swift" "$ICONSET_DIR" >/dev/null 2>&1; then
  if ! iconutil -c icns "$ICONSET_DIR" -o "$APP_BUNDLE/Contents/Resources/AppIcon.icns"; then
    echo "Warning: failed to build AppIcon.icns; continuing without a custom icon." >&2
  fi
else
  echo "Warning: icon generation failed; continuing without a custom icon." >&2
fi

cat > "$APP_BUNDLE/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key>
  <string>en</string>
  <key>CFBundleExecutable</key>
  <string>spidermac</string>
  <key>CFBundleIconFile</key>
  <string>AppIcon</string>
  <key>CFBundleIdentifier</key>
  <string>$BUNDLE_ID</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>CFBundleName</key>
  <string>$APP_NAME</string>
  <key>CFBundleDisplayName</key>
  <string>SpiderMac</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>$VERSION</string>
  <key>CFBundleVersion</key>
  <string>$(git -C "$ROOT_DIR" rev-list --count HEAD 2>/dev/null || echo 1)</string>
  <key>LSApplicationCategoryType</key>
  <string>public.app-category.entertainment</string>
  <key>LSMinimumSystemVersion</key>
  <string>14.0</string>
  <key>LSUIElement</key>
  <true/>
  <key>NSHighResolutionCapable</key>
  <true/>
  <key>NSHumanReadableCopyright</key>
  <string>Copyright © 2026 SpiderMac. All rights reserved.</string>
</dict>
</plist>
EOF

# Drop debug symbols, which carry local build paths.
strip -S -x "$APP_BUNDLE/Contents/MacOS/spidermac"

# Ad-hoc signature, enough to run it on the Mac that built it
codesign --force --sign - "$APP_BUNDLE"

echo "Done: $APP_BUNDLE"
