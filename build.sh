#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

APP_NAME="Pomodoro"
BUILD_DIR="build"
APP="$BUILD_DIR/$APP_NAME.app"
DEST="$HOME/Applications/$APP_NAME.app"
FLAGS=(-swift-version 5 -O -target arm64-apple-macos14.0 -sdk "$(xcrun --show-sdk-path)")

if [[ "${1:-}" == "test" ]]; then
  mkdir -p "$BUILD_DIR"
  swiftc "${FLAGS[@]}" Sources/Model/*.swift Sources/Store/DataStore.swift Tests/*.swift -o "$BUILD_DIR/tests"
  "$BUILD_DIR/tests"
  exit
fi

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
swiftc "${FLAGS[@]}" -parse-as-library Sources/*.swift Sources/Model/*.swift Sources/Store/*.swift Sources/Views/*.swift -o "$APP/Contents/MacOS/$APP_NAME"
cp Resources/Info.plist "$APP/Contents/Info.plist"
codesign --force --deep --sign - "$APP"

pkill -x "$APP_NAME" 2>/dev/null || true
sleep 0.5
mkdir -p "$HOME/Applications"
rm -rf "$DEST"
cp -R "$APP" "$DEST"
open "$DEST"
echo "Installed $DEST"
