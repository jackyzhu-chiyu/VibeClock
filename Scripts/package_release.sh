#!/bin/zsh
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
BUILD_DIR="$ROOT_DIR/build"
APP_BUNDLE="$BUILD_DIR/BJClockUsageBar.app"
ZIP_OUT="$BUILD_DIR/BJClockUsageBar-macOS-arm64.zip"
DMG_OUT="$BUILD_DIR/BJClockUsageBar-macOS-arm64.dmg"

"$ROOT_DIR/build.sh"

rm -f "$ZIP_OUT" "$DMG_OUT"
/usr/bin/ditto -c -k --keepParent "$APP_BUNDLE" "$ZIP_OUT"
echo "Packaged ZIP: $ZIP_OUT"

if hdiutil create -volname "BJClockUsageBar" -srcfolder "$APP_BUNDLE" -ov -format UDZO "$DMG_OUT" >/dev/null 2>&1; then
  echo "Packaged DMG: $DMG_OUT"
else
  echo "Note: DMG creation skipped in restricted environment (ZIP artifact ready)."
fi
