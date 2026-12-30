#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# Both kinds of Mac, since this is the copy other people download
SWIFTPM_FLAGS="--arch arm64 --arch x86_64" "$ROOT_DIR/scripts/build-app.sh"

DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/SpiderMac.app"
DMG_PATH="$DIST_DIR/SpiderMac.dmg"
STAGE_DIR="$(mktemp -d)"
trap 'rm -rf "$STAGE_DIR"' EXIT

rm -rf "$DMG_PATH"
cp -R "$APP_BUNDLE" "$STAGE_DIR/"
ln -s /Applications "$STAGE_DIR/Applications"

echo "Creating $DMG_PATH..."
hdiutil create -volname "spidermac" -srcfolder "$STAGE_DIR" -ov -format UDZO "$DMG_PATH" >/dev/null

echo "Done: $DMG_PATH"
