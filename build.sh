#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SRC="$SCRIPT_DIR/Sources"
OUT_DIR="$SCRIPT_DIR/build"
APP="$OUT_DIR/BerryDock.app"
SDK="$(xcrun --show-sdk-path)"
ARCH="$(uname -m)"

echo "==> Building BerryDock for macOS ($ARCH)..."
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$SCRIPT_DIR/Resources/Info.plist" "$APP/Contents/Info.plist"

# Generate universal BlackBerry 10 AppIcon.icns from vector script if not cached
if [ ! -f "$APP/Contents/Resources/AppIcon.icns" ]; then
  echo "==> Generating AppIcon.icns..."
  TMP_ICONSET="$OUT_DIR/BerryDock.iconset"
  TMP_PREVIEW="$OUT_DIR/icon-1024.png"
  rm -rf "$TMP_ICONSET"
  swift "$SCRIPT_DIR/scripts/make_icon.swift" "$TMP_ICONSET" "$TMP_PREVIEW"
  iconutil -c icns "$TMP_ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"
  rm -rf "$TMP_ICONSET" "$TMP_PREVIEW"
fi

rm -f "$APP/Contents/MacOS/BerryDock"

swiftc \
  -O \
  -swift-version 5 \
  -parse-as-library \
  -sdk "$SDK" \
  -target "${ARCH}-apple-macosx14.0" \
  -framework SwiftUI \
  -framework AppKit \
  -framework Network \
  -framework UniformTypeIdentifiers \
  "$SRC/Models.swift" \
  "$SRC/LocalNetworkBridge.swift" \
  "$SRC/SSHService.swift" \
  "$SRC/InteractiveTerminal.swift" \
  "$SRC/AppState.swift" \
  "$SRC/SettingsView.swift" \
  "$SRC/ExtraViews.swift" \
  "$SRC/Views.swift" \
  "$SRC/BerryDockApp.swift" \
  -o "$APP/Contents/MacOS/BerryDock"

xattr -cr "$APP" 2>/dev/null || true
codesign --force --deep --sign - --identifier com.berrydock.app "$APP"
echo "==> Done! App bundle ready at: $APP"
