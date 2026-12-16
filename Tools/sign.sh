#!/bin/bash
# Signs a built Bellboy with the "Bellboy Local Signing" identity, from the inside out: the updater's pieces, the fan
# helper, then the app. Tools/install.sh and Tools/release.sh both use it, so every Bellboy is signed the same way and
# macOS keeps its permissions from one version to the next.
#
#   Tools/sign.sh <path to Bellboy.app>      ends with 2 when this Mac doesn't have the identity
set -euo pipefail

APP="$1"
NAME="Bellboy Local Signing"
KEYCHAIN="$HOME/Library/Keychains/bellboy-signing.keychain-db"
{ [ -f "$KEYCHAIN" ] && security find-identity -p codesigning "$KEYCHAIN" | grep -q "$NAME"; } || exit 2

security unlock-keychain -p "" "$KEYCHAIN"
sign() {
    local said
    said=$(codesign --force --sign "$NAME" --keychain "$KEYCHAIN" "$@" 2>&1) || { echo "Couldn't sign ${*: -1}: $said" >&2; exit 1; }
}

SPARKLE="$APP/Contents/Frameworks/Sparkle.framework"
# Only sandboxed apps need these two, and Bellboy isn't one.
rm -rf "$SPARKLE/XPCServices" "$SPARKLE/Versions/B/XPCServices"
sign --options runtime "$SPARKLE/Versions/B/Autoupdate"
sign --options runtime "$SPARKLE/Versions/B/Updater.app"
sign "$SPARKLE"
sign --options runtime "$APP/Contents/MacOS/BellboyFans"
sign "$APP"
codesign --verify --strict --deep "$APP"
