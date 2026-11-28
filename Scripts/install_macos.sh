#!/bin/zsh
set -euo pipefail

ZIP_URL="https://github.com/jackyzhu-chiyu/VibeClock/releases/latest/download/BJClockUsageBar-macOS-arm64.zip"
TMP_DIR="$(mktemp -d /tmp/vibeclock-install.XXXXXX)"
trap 'rm -rf "$TMP_DIR"' EXIT

echo "⬇️  Downloading VibeClock (BJClockUsageBar)..."
curl -fsSL "$ZIP_URL" -o "$TMP_DIR/VibeClock.zip"

echo "📦 Extracting..."
/usr/bin/ditto -xk "$TMP_DIR/VibeClock.zip" "$TMP_DIR"

if [[ ! -d "$TMP_DIR/BJClockUsageBar.app" ]]; then
  echo "❌ BJClockUsageBar.app not found in release archive." >&2
  exit 1
fi

pkill -x BJClockUsageBar >/dev/null 2>&1 || true
sleep 0.4
rm -rf /Applications/BJClockUsageBar.app
cp -R "$TMP_DIR/BJClockUsageBar.app" /Applications/BJClockUsageBar.app
xattr -cr /Applications/BJClockUsageBar.app

echo "🚀 Launching VibeClock..."
open -a /Applications/BJClockUsageBar.app
echo "✅ Installed at /Applications/BJClockUsageBar.app"
