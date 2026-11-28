#!/bin/zsh
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
BUILD_DIR="$ROOT_DIR/build"
APP_BUNDLE="$BUILD_DIR/BJClockUsageBar.app"
MACOS_DIR="$APP_BUNDLE/Contents/MacOS"
RESOURCES_DIR="$APP_BUNDLE/Contents/Resources"

rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

cp "$ROOT_DIR/Info.plist" "$APP_BUNDLE/Contents/Info.plist"

mkdir -p /tmp/swift_module_cache /tmp/clang_module_cache
export CLANG_MODULE_CACHE_PATH=/tmp/clang_module_cache

# Generate AppIcon.icns directly in Swift
swift -module-cache-path /tmp/swift_module_cache "$ROOT_DIR/Scripts/make_icon.swift" "$RESOURCES_DIR/AppIcon.icns"

SOURCES=(
  "$ROOT_DIR/Sources/L10n.swift"
  "$ROOT_DIR/Sources/Models.swift"
  "$ROOT_DIR/Sources/BeijingClock.swift"
  "$ROOT_DIR/Sources/FileScanCache.swift"
  "$ROOT_DIR/Sources/ConvenienceServices.swift"
  "$ROOT_DIR/Sources/GaugeIconRenderer.swift"
  "$ROOT_DIR/Sources/Providers/AntigravityProvider.swift"
  "$ROOT_DIR/Sources/Providers/ClaudeCodeProvider.swift"
  "$ROOT_DIR/Sources/Providers/CodexProvider.swift"
  "$ROOT_DIR/Sources/Providers/APIProviders.swift"
  "$ROOT_DIR/Sources/Providers/UsageManager.swift"
  "$ROOT_DIR/Sources/PopoverViewController.swift"
  "$ROOT_DIR/Sources/PreferencesWindowController.swift"
  "$ROOT_DIR/Sources/StatusBarController.swift"
  "$ROOT_DIR/Sources/main.swift"
)

echo "Compiling BJClockUsageBar.app..."
swiftc \
  -O \
  -swift-version 5 \
  -module-cache-path /tmp/swift_module_cache \
  -target arm64-apple-macosx14.0 \
  -framework AppKit \
  -framework ServiceManagement \
  -framework Combine \
  -framework UserNotifications \
  "${SOURCES[@]}" \
  -o "$MACOS_DIR/BJClockUsageBar"

codesign --force --deep --sign - "$APP_BUNDLE" >/dev/null 2>&1 || true

echo "Built: $APP_BUNDLE"
