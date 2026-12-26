#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_NAME="FrostVeil"
APP_BUNDLE="$ROOT_DIR/build/${APP_NAME}.app"
CONTENTS="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS/MacOS"
RESOURCES_DIR="$CONTENTS/Resources"

UNIVERSAL=0
if [ "${1:-}" = "--universal" ]; then
  UNIVERSAL=1
fi

rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

COMMON_FLAGS=(
  -O
  -framework AppKit
  -framework SwiftUI
  -framework Combine
  -framework AVFoundation
  -framework CoreGraphics
  -framework QuartzCore
)

if [ "$UNIVERSAL" -eq 1 ]; then
  TMP_BIN_DIR="$(mktemp -d)"
  trap 'rm -rf "$TMP_BIN_DIR"' EXIT

  swiftc "${COMMON_FLAGS[@]}" -target arm64-apple-macosx13.0 "$ROOT_DIR"/Sources/*.swift -o "$TMP_BIN_DIR/${APP_NAME}_arm64"
  swiftc "${COMMON_FLAGS[@]}" -target x86_64-apple-macosx13.0 "$ROOT_DIR"/Sources/*.swift -o "$TMP_BIN_DIR/${APP_NAME}_x86_64"
  lipo -create "$TMP_BIN_DIR/${APP_NAME}_arm64" "$TMP_BIN_DIR/${APP_NAME}_x86_64" -output "$MACOS_DIR/$APP_NAME"
else
  swiftc "${COMMON_FLAGS[@]}" -target arm64-apple-macosx13.0 "$ROOT_DIR"/Sources/*.swift -o "$MACOS_DIR/$APP_NAME"
fi

cp "$ROOT_DIR/Info.plist" "$CONTENTS/Info.plist"

if [ -f "$ROOT_DIR/Resources/AppIcon.icns" ]; then
  cp "$ROOT_DIR/Resources/AppIcon.icns" "$RESOURCES_DIR/AppIcon.icns"
fi

if [ -d "$ROOT_DIR/Resources/Sounds" ]; then
  mkdir -p "$RESOURCES_DIR/Sounds"
  cp "$ROOT_DIR/Resources/Sounds/"*.mp3 "$RESOURCES_DIR/Sounds/"
fi

if [ -d "$ROOT_DIR/Resources/Textures" ]; then
  mkdir -p "$RESOURCES_DIR/Textures"
  cp "$ROOT_DIR/Resources/Textures/"*.png "$RESOURCES_DIR/Textures/"
fi

if [ -d "$ROOT_DIR/Resources/HolidayIcons" ]; then
  mkdir -p "$RESOURCES_DIR/HolidayIcons"
  cp "$ROOT_DIR/Resources/HolidayIcons/"*.png "$RESOURCES_DIR/HolidayIcons/"
fi

if [ -d "$ROOT_DIR/Resources/HardwareUI" ]; then
  mkdir -p "$RESOURCES_DIR/HardwareUI"
  cp "$ROOT_DIR/Resources/HardwareUI/"*.png "$RESOURCES_DIR/HardwareUI/"
fi

codesign --force --deep --sign - "$APP_BUNDLE" >/dev/null 2>&1 || true

echo "Built: $APP_BUNDLE"
lipo -info "$MACOS_DIR/$APP_NAME"
du -sh "$APP_BUNDLE"
