#!/bin/bash
# Builds Bellboy, installs it in /Applications and starts it.
# If Tools/signing-identity.sh was run once, it signs with that identity, so macOS keeps
# Bellboy's Accessibility and camera permissions from one build to the next.
set -euo pipefail
cd "$(dirname "$0")/.."

NAME="Bellboy Local Signing"
KEYCHAIN="$HOME/Library/Keychains/bellboy-signing.keychain-db"
APP=/Applications/Bellboy.app

xcodegen generate >/dev/null
xcodebuild -project Bellboy.xcodeproj -scheme Bellboy -configuration Release -derivedDataPath build build 2>&1 \
    | grep -E "error:|BUILD (SUCCEEDED|FAILED)" || true
BUILT=build/Build/Products/Release/Bellboy.app
[ -d "$BUILT" ] || { echo "The build failed."; exit 1; }

# A running Bellboy may be the only thing keeping a closed Mac awake. Restarting it would put the Mac to sleep.
if pgrep -xq Bellboy && ioreg -r -k AppleClamshellState -d 1 | grep -q '"AppleClamshellState" = Yes'; then
    echo "The lid is closed and Bellboy is running. Open the lid, then run this again."
    exit 1
fi

pkill -x Bellboy 2>/dev/null || true
sleep 2
rm -rf "$APP"
ditto "$BUILT" "$APP"

if [ -f "$KEYCHAIN" ] && security find-identity -p codesigning "$KEYCHAIN" | grep -q "$NAME"; then
    security unlock-keychain -p "" "$KEYCHAIN"
    codesign --force --sign "$NAME" --keychain "$KEYCHAIN" "$APP" 2>/dev/null
    echo "Signed with \"$NAME\"."
else
    echo "Signed for this build only. Run Tools/signing-identity.sh once to keep permissions across builds."
fi
codesign --verify --strict "$APP"

open -g "$APP"
echo "Bellboy is installed and running."
