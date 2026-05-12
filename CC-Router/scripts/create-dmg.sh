#!/bin/bash
set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
TMP_DIR=""

cleanup() { rm -rf "$TMP_DIR"; }
trap cleanup EXIT

cd "$PROJECT_DIR"

if [ -z "$1" ]; then
  echo -e "${RED}Usage: $0 <version> (e.g. $0 1.2.0)${NC}"
  exit 1
fi
VERSION="$1"
DMG_NAME="CC-Router-${VERSION}.dmg"

PBXFILE="CC-Router.xcodeproj/project.pbxproj"
CURRENT_BUILD=$(grep -m1 'CURRENT_PROJECT_VERSION = ' "$PBXFILE" | sed 's/.*CURRENT_PROJECT_VERSION = \([0-9]*\);/\1/')
NEW_BUILD=$((CURRENT_BUILD + 1))

sed -i '' \
  -e "s/MARKETING_VERSION = .*;/MARKETING_VERSION = ${VERSION};/g" \
  -e "s/CURRENT_PROJECT_VERSION = [0-9]*/CURRENT_PROJECT_VERSION = ${NEW_BUILD}/g" \
  "$PBXFILE"

echo -e "${GREEN}Version: ${VERSION} (build ${NEW_BUILD})${NC}"
echo -e "${GREEN}Building CC-Router...${NC}"

xcodebuild \
  -scheme CC-Router \
  -configuration Release \
  -derivedDataPath build \
  -destination 'platform=macOS' \
  clean build

APP_PATH=$(find build -name "CC-Router.app" -type d | head -n 1)

if [ -z "$APP_PATH" ]; then
  echo -e "${RED}Error: Could not find built app${NC}"
  exit 1
fi

echo -e "${GREEN}App built at: $APP_PATH${NC}"
echo -e "${GREEN}Creating DMG: $DMG_NAME${NC}"

TMP_DIR=$(mktemp -d)
cp -R "$APP_PATH" "$TMP_DIR/"

cat > "$TMP_DIR/INSTALL.md" << 'EOF'
# CC-Router Installation Guide

## Quick Install
1. Drag CC-Router.app to the Applications folder
2. Run the following command in Terminal to fix the app:
   ```
   xattr -cr /Applications/CC-Router.app
   ```
3. Launch CC-Router from Applications

## Why do I need to run xattr?
This command removes extended attributes that macOS adds when downloading DMG files. These attributes can prevent the app from launching properly.

## Setup
1. If CC-Router CLI is not installed, click "Install" in Settings to install via npm
2. Configure your LLM providers (API keys, base URLs, models)
3. Set up route mapping (Opus/Sonnet/Haiku → provider models)
4. Copy the shell exports from Settings → Integration into your shell profile

EOF

if command -v create-dmg &> /dev/null; then
  echo -e "${GREEN}Using create-dmg...${NC}"
  create-dmg \
    --volname "CC-Router" \
    --window-pos 200 120 \
    --window-size 600 400 \
    --icon-size 100 \
    --icon "CC-Router.app" 175 190 \
    --hide-extension "CC-Router.app" \
    --app-drop-link 425 190 \
    --no-internet-enable \
    "$DMG_NAME" \
    "$TMP_DIR/"
else
  echo -e "${YELLOW}create-dmg not found, using hdiutil...${NC}"
  echo -e "${YELLOW}Install create-dmg with: brew install create-dmg${NC}"
  ln -s /Applications "$TMP_DIR/Applications"
  hdiutil create -volname "CC-Router" -srcfolder "$TMP_DIR" -ov -format UDZO "$DMG_NAME"
fi

rm -f rw.*."$DMG_NAME"
shasum -a 256 "$DMG_NAME" > "${DMG_NAME}.sha256"

echo -e "${GREEN}✓ DMG created: $DMG_NAME${NC}"
echo -e "${GREEN}✓ Checksum: ${NC}"
cat "${DMG_NAME}.sha256"

echo ""
echo -e "${GREEN}To test the DMG:${NC}"
echo -e "  1. Open $DMG_NAME"
echo -e "  2. Drag CC-Router to Applications"
echo -e "  3. Launch from Applications folder"
