#!/bin/bash
# Builds a Bellboy download: a disk image with the app for Apple silicon and Intel, signed with the
# same identity as Tools/install.sh, so macOS keeps Bellboy's permissions from one version to the next.
#
#   Tools/release.sh            builds dist/Bellboy-<version>.dmg and checks it
#   Tools/release.sh --publish  also tags v<version> on GitHub and publishes the release with the disk image
#
# The version is MARKETING_VERSION in project.yml. Raise it (and CURRENT_PROJECT_VERSION) before a new release.
#
# Not notarized: that needs a paid Apple Developer account. Until then a downloaded Bellboy opens after one
# extra step, System Settings › Privacy & Security › Open Anyway, which the release notes explain.
set -euo pipefail
cd "$(dirname "$0")/.."

NAME="Bellboy Local Signing"
KEYCHAIN="$HOME/Library/Keychains/bellboy-signing.keychain-db"
REPO=germanndarian/Bellboy
PUBLISH=false
[ "${1:-}" = "--publish" ] && PUBLISH=true

VERSION=$(sed -n 's/^ *MARKETING_VERSION: *"\(.*\)"/\1/p' project.yml)
BUILD=$(sed -n 's/^ *CURRENT_PROJECT_VERSION: *"\(.*\)"/\1/p' project.yml)
[ -n "$VERSION" ] && [ -n "$BUILD" ] || { echo "No MARKETING_VERSION or CURRENT_PROJECT_VERSION in project.yml."; exit 1; }
TAG="v$VERSION"
DMG="dist/Bellboy-$VERSION.dmg"

if ! { [ -f "$KEYCHAIN" ] && security find-identity -p codesigning "$KEYCHAIN" | grep -q "$NAME"; }; then
    echo "No \"$NAME\" identity on this Mac. Releases are signed with it so permissions survive updates."
    echo "Run Tools/signing-identity.sh once, on the Mac that makes the releases."
    exit 1
fi

if $PUBLISH; then
    # A release is made from exactly what is on GitHub's main.
    git fetch -q origin
    [ -z "$(git status --porcelain)" ] || { echo "There are uncommitted changes. Commit or stash them first."; exit 1; }
    [ "$(git rev-parse HEAD)" = "$(git rev-parse origin/main)" ] || { echo "Check out origin/main, as it is on GitHub, first."; exit 1; }
    if git ls-remote --exit-code --tags origin "refs/tags/$TAG" >/dev/null; then
        echo "$TAG is already released. Raise MARKETING_VERSION in project.yml first."
        exit 1
    fi
fi

WORK=$(mktemp -d)
MOUNT=""
cleanup() {
    [ -n "$MOUNT" ] && hdiutil detach -quiet "$MOUNT" 2>/dev/null || true
    rm -rf "$WORK"
}
trap cleanup EXIT

echo "Building Bellboy $VERSION ($BUILD) for Apple silicon and Intel…"
xcodegen generate >/dev/null
xcodebuild -project Bellboy.xcodeproj -scheme Bellboy -configuration Release -derivedDataPath "$WORK/build" \
    ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO build 2>&1 | grep -E "^/.*: error: |BUILD (SUCCEEDED|FAILED)" || true
APP="$WORK/build/Build/Products/Release/Bellboy.app"
[ -d "$APP" ] || { echo "The build failed."; exit 1; }
ARCHS=$(lipo -archs "$APP/Contents/MacOS/Bellboy")
[[ "$ARCHS" == *arm64* && "$ARCHS" == *x86_64* ]] || { echo "Expected a universal app, got: $ARCHS"; exit 1; }

security unlock-keychain -p "" "$KEYCHAIN"
codesign --force --sign "$NAME" --keychain "$KEYCHAIN" "$APP" 2>/dev/null
codesign --verify --strict --deep "$APP"
# Every release must carry the same designated requirement, or users lose their permissions on update.
REQUIREMENT=$(codesign -d -r- "$APP" 2>&1)
[[ "$REQUIREMENT" == *'identifier "com.germanndarian.bellboy"'* && "$REQUIREMENT" == *"certificate leaf = H"* ]] \
    || { echo "Unexpected signing requirement: $REQUIREMENT"; exit 1; }

echo "Making the disk image…"
# What the window shows: the app, a shortcut to Applications, the background picture and the volume's icon.
# The dot files stay hidden in Finder.
VOLUME="Bellboy $VERSION"
[ -d "/Volumes/$VOLUME" ] && { echo "Eject \"$VOLUME\" first, so Finder lays out the new one."; exit 1; }
mkdir -p "$WORK/image/.background" dist
ditto "$APP" "$WORK/image/Bellboy.app"
ln -s /Applications "$WORK/image/Applications"
cp Tools/DiskImage/background.tiff "$WORK/image/.background/background.tiff"

# A writable image first, so Finder can save the window's layout in it.
SIZE_MB=$(( $(du -sm "$WORK/image" | cut -f1) + 20 ))
hdiutil create -quiet -volname "$VOLUME" -srcfolder "$WORK/image" -fs HFS+ -format UDRW -size "${SIZE_MB}m" -ov "$WORK/writable.dmg"
MOUNT=$(hdiutil attach -noautoopen "$WORK/writable.dmg" 2>/dev/null | awk -F'\t' '/\/Volumes\//{print $NF}')
[ "$MOUNT" = "/Volumes/$VOLUME" ] || { echo "The image mounted at \"$MOUNT\" instead of /Volumes/$VOLUME."; exit 1; }
# Picture 660 × 420, icons 112 pt at (170, 226) and (490, 226): DiskImageLayout in Tools/DiskImageArt.swift.
# Finder's window is taller by its title bar, so the whole picture shows.
# The first time, macOS asks whether this may control Finder. Allow it, or the window keeps the plain look.
osascript Tools/DiskImage/layout.applescript "$VOLUME" 660 452 112 170 226 490 226 \
    || { echo "Finder couldn't lay out the window. Allow control of Finder in System Settings › Privacy & Security › Automation."; exit 1; }
[ -f "$MOUNT/.DS_Store" ] || { echo "Finder didn't save the layout."; exit 1; }
# The disk's own icon, shown in Finder's sidebar and on the desktop. After the layout: Finder deletes it while saving.
cp "$APP/Contents/Resources/AppIcon.icns" "$MOUNT/.VolumeIcon.icns"
xcrun SetFile -a C "$MOUNT"
rm -rf "$MOUNT/.fseventsd" "$MOUNT/.Trashes"
sync
hdiutil detach -quiet "$MOUNT"
MOUNT=""
rm -f "$DMG"
hdiutil convert -quiet "$WORK/writable.dmg" -format UDZO -imagekey zlib-level=9 -o "$DMG"
codesign --force --sign "$NAME" --keychain "$KEYCHAIN" "$DMG" 2>/dev/null

# Check the image the way a download would be used: mount it and look at the app inside.
MOUNT=$(hdiutil attach -nobrowse -readonly "$DMG" 2>/dev/null | awk -F'\t' '/\/Volumes\//{print $NF}')
codesign --verify --strict --deep "$MOUNT/Bellboy.app"
SHIPPED=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$MOUNT/Bellboy.app/Contents/Info.plist")
[ "$SHIPPED" = "$VERSION" ] || { echo "The app in the image says $SHIPPED, expected $VERSION."; exit 1; }
hdiutil detach -quiet "$MOUNT"
MOUNT=""

SHA=$(shasum -a 256 "$DMG" | cut -d' ' -f1)
SIZE=$(du -h "$DMG" | cut -f1 | tr -d ' ')
echo "Made $DMG ($SIZE, $ARCHS)."
echo "SHA-256: $SHA"

$PUBLISH || { echo "Not published. Run with --publish to put it on GitHub."; exit 0; }

NOTES="$WORK/notes.md"
cat > "$NOTES" <<NOTES
Bellboy $VERSION for macOS 26 or later, on Apple silicon and Intel.

### Install

1. Download **Bellboy-$VERSION.dmg** below, open it and drag Bellboy to Applications.
2. Open Bellboy from Applications. macOS says it can't check it for malicious software: click **Done**.
3. Open **System Settings › Privacy & Security**, scroll down and click **Open Anyway** next to Bellboy, then confirm.

You only do step 3 once. Bellboy then opens normally and walks you through the rest.

### Why the extra step

Bellboy isn't notarized by Apple yet: that needs a paid developer account. It's signed with Bellboy's own
certificate, the same for every release, so macOS keeps its Accessibility and camera permissions when you update.
It also uses a few private macOS calls (for monitor brightness, the lock screen, hiding menu bar icons and the
invisible screen that keeps a closed Mac unlocked), so it can never be in the App Store. If a macOS update removes
one of them, Bellboy turns that feature off instead of crashing.

Bellboy doesn't update itself yet: to update, download the new version and drag it over the old one.

SHA-256 of the disk image: \`$SHA\`
NOTES

git tag -a "$TAG" -m "Bellboy $VERSION"
git push -q origin "$TAG"
gh release create "$TAG" "$DMG" --repo "$REPO" --title "Bellboy $VERSION" --notes-file "$NOTES"
echo "Published https://github.com/$REPO/releases/tag/$TAG"
