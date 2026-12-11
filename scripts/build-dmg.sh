#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
"$ROOT_DIR/scripts/build-app.sh"

DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/SpiderMac.app"
DMG_PATH="$DIST_DIR/SpiderMac.dmg"
STAGE_DIR="/tmp/spidermac-dmg-stage"

rm -rf "$STAGE_DIR" "$DMG_PATH"
mkdir -p "$STAGE_DIR"
cp -R "$APP_BUNDLE" "$STAGE_DIR/"
ln -s /Applications "$STAGE_DIR/Applications"

echo "Creating $DMG_PATH..."
hdiutil create -volname "spidermac" -srcfolder "$STAGE_DIR" -ov -format UDZO "$DMG_PATH" >/dev/null
rm -rf "$STAGE_DIR"

echo "Done: $DMG_PATH"
