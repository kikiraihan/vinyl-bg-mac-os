#!/usr/bin/env bash
# Build VinylBG.app (release) ke folder build/.
# ARCH=universal ./scripts/build-app.sh → binary universal (arm64 + x86_64), dipakai CI rilis.
set -euo pipefail

cd "$(dirname "$0")/.."
APP_NAME="VinylBG"
BUILD_DIR="build"
APP="$BUILD_DIR/$APP_NAME.app"

ARCH="${ARCH:-native}"
if [ "$ARCH" = "universal" ]; then
  ARCH_FLAGS=(--arch arm64 --arch x86_64)
else
  ARCH_FLAGS=()
fi

echo "▸ Compiling (release, $ARCH)..."
swift build -c release ${ARCH_FLAGS[@]+"${ARCH_FLAGS[@]}"}
BIN="$(swift build -c release ${ARCH_FLAGS[@]+"${ARCH_FLAGS[@]}"} --show-bin-path)/$APP_NAME"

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
