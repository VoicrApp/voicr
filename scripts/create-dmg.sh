#!/bin/bash
set -euo pipefail

# Create a polished DMG for Voicr Desktop distribution
# Requires: brew install create-dmg

APP_NAME="Voicr Desktop"
APP_PATH="./build/Voicr Desktop.app"
DMG_NAME="VoicrDesktop"
DMG_PATH="./build/${DMG_NAME}.dmg"
VOLUME_NAME="Voicr Desktop"

# Read version from Xcode project
# Use @2x image at 144 DPI — Finder treats it as 540x368 points but renders at full Retina resolution
BG_IMG="$(dirname "$0")/../assets/dmg-background@2x.png"

echo "==> Creating DMG for ${APP_NAME}..."

# Check that the app exists
if [ ! -d "$APP_PATH" ]; then
    echo "Error: ${APP_PATH} not found. Run 'make dmg' first to build and export."
    exit 1
fi

# Clean up any previous DMG
rm -f "$DMG_PATH"

# Create DMG using create-dmg
create-dmg \
    --volname "$VOLUME_NAME" \
    --background "$BG_IMG" \
    --window-pos 200 120 \
    --window-size 540 368 \
    --icon-size 80 \
    --icon "$APP_NAME.app" 130 160 \
    --app-drop-link 410 160 \
    --hide-extension "$APP_NAME.app" \
    --no-internet-enable \
    "$DMG_PATH" \
    "$APP_PATH"

echo "==> Done! DMG created:"
echo "    ${DMG_PATH}"
echo "    Size: $(du -h "$DMG_PATH" | cut -f1)"
