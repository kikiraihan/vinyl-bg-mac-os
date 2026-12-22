#!/usr/bin/env bash
# Build VinylBG.app (release) ke folder build/.
set -euo pipefail

cd "$(dirname "$0")/.."
APP_NAME="VinylBG"
BUILD_DIR="build"
APP="$BUILD_DIR/$APP_NAME.app"

echo "▸ Compiling (release)..."
swift build -c release
BIN="$(swift build -c release --show-bin-path)/$APP_NAME"

echo "▸ Assembling ${APP}..."
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/$APP_NAME"
cp Resources/Info.plist "$APP/Contents/Info.plist"
if [ -f Resources/AppIcon.icns ]; then
  cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
  /usr/libexec/PlistBuddy -c "Add :CFBundleIconFile string AppIcon" "$APP/Contents/Info.plist" || true
fi

echo "▸ Signing (ad-hoc)..."
codesign --force --deep --options runtime \
  --entitlements Resources/VinylBG.entitlements \
  --sign - "$APP"

echo "✓ Done: $APP"
echo "  Jalankan: open \"$APP\""
