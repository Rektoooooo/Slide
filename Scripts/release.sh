#!/bin/sh
# Builds the last commit (not the working tree), signed with Developer ID, notarizes and staples it, and writes
# build/dist/Slide-<version>.zip and .dmg ready for a GitHub release. Needs the `notary` notarytool profile for team
# PH3V9JYRDW (xcrun notarytool store-credentials notary …).
# SKIP_NOTARIZE=1 skips every notarytool, stapler and spctl step, to check the build and the DMG's look without it.
set -eu

cd "$(dirname "$0")/.."
SRC=build/release-src
BUILT=$SRC/build/Build/Products/Release/Slide.app
PROFILE=${NOTARY_PROFILE:-notary}
if [ "${SKIP_NOTARIZE:-0}" = 1 ]; then NOTARIZE=false; else NOTARIZE=true; fi

rm -rf "$SRC"
mkdir -p "$SRC" build/dist
git archive HEAD | tar -x -C "$SRC"
echo "Building $(git rev-parse --short HEAD)…"
(cd "$SRC" && xcodegen generate --quiet && xcodebuild -project Slide.xcodeproj -scheme Slide -configuration Release \
    -derivedDataPath build -destination 'platform=macOS,arch=arm64' build -quiet)

VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" "$BUILT/Contents/Info.plist")
ZIP=build/dist/Slide-$VERSION.zip
codesign --verify --deep --strict "$BUILT"

# Notarize a zip of the app, staple the ticket to the app itself, then zip the stapled app for download.
rm -f "$ZIP"
ditto -c -k --keepParent "$BUILT" "$ZIP"
if $NOTARIZE; then
    xcrun notarytool submit "$ZIP" --keychain-profile "$PROFILE" --wait
    xcrun stapler staple "$BUILT"
    rm -f "$ZIP"
    ditto -c -k --keepParent "$BUILT" "$ZIP"
    spctl --assess --type execute -vv "$BUILT"
fi

# The DMG: the app next to an /Applications link, in a window laid out over the art from Scripts/dmg/background.swift.
# Both use these numbers: the window's content size, and the icon centres in points from its top-left.
WIN_W=660 WIN_H=420 ICON_SIZE=128 ICON_Y=220 APP_X=165 LINK_X=495
TITLE_BAR=32 # Finder's window bounds include the title bar: 32 pt on macOS 27.
DMG=build/dist/Slide-$VERSION.dmg
RW=build/dmg-rw.dmg
STAGE=build/dmg-stage
ART=build/dmg-art
rm -rf "$STAGE" "$ART" "$RW" "$DMG"
mkdir -p "$STAGE" "$ART"
ditto "$BUILT" "$STAGE/Slide.app"
ln -s /Applications "$STAGE/Applications"
swift Scripts/dmg/background.swift "$ART" $WIN_W $WIN_H $ICON_SIZE $ICON_Y $APP_X $LINK_X
tiffutil -cathidpicheck "$ART/background.png" "$ART/background@2x.png" -out "$ART/background.tiff"

# A writable image, with room for the art, the volume icon and Finder's .DS_Store.
hdiutil create -volname Slide -srcfolder "$STAGE" -fs HFS+ -format UDRW -size "$(($(du -sm "$STAGE" | cut -f1) + 20))m" \
    -ov "$RW" -quiet

# Mount it where hdiutil says, after ejecting any earlier Slide disk so this one isn't "Slide 1".
if [ -d /Volumes/Slide ]; then hdiutil detach /Volumes/Slide -quiet || hdiutil detach /Volumes/Slide -force -quiet; fi
ATTACHED=$(hdiutil attach "$RW" -readwrite -noverify -noautoopen)
DEV=$(printf '%s\n' "$ATTACHED" | awk 'NR == 1 { print $1 }')
MNT=$(printf '%s\n' "$ATTACHED" | awk -F '\t' '/\/Volumes\// { print $NF }')
trap 'hdiutil detach "$DEV" -force -quiet 2>/dev/null || true' EXIT

mkdir "$MNT/.background"
cp "$ART/background.tiff" "$MNT/.background/background.tiff"

# Finder writes the window's look into the volume's .DS_Store. The first run asks to let this app control Finder.
if ! osascript - "$MNT" $WIN_W $WIN_H $TITLE_BAR $ICON_SIZE $ICON_Y $APP_X $LINK_X <<'EOF'
on run argv
    set mnt to item 1 of argv
    set {winW, winH, titleBar, iconSize, iconY, appX, linkX} to {(item 2 of argv) as integer, ¬
        (item 3 of argv) as integer, (item 4 of argv) as integer, (item 5 of argv) as integer, ¬
        (item 6 of argv) as integer, (item 7 of argv) as integer, (item 8 of argv) as integer}
    tell application "Finder"
        set dmg to disk (POSIX file mnt as alias)
        open dmg
        set w to container window of dmg
        set current view of w to icon view
        set toolbar visible of w to false
        set statusbar visible of w to false
        set pathbar visible of w to false
        set bounds of w to {200, 120, 200 + winW, 120 + titleBar + winH}
        set opts to icon view options of w
        set arrangement of opts to not arranged
        set icon size of opts to iconSize
        set text size of opts to 12
        set label position of opts to bottom
        set shows item info of opts to false
        set shows icon preview of opts to true
        set background picture of opts to (POSIX file (mnt & "/.background/background.tiff") as alias)
        set position of item "Slide.app" of dmg to {appX, iconY}
        set position of item "Applications" of dmg to {linkX, iconY}
        close w
        open dmg
        update dmg without registering applications
        delay 1
        close container window of dmg
    end tell
end run
EOF
then
    echo "Couldn't lay out the DMG window in Finder. If macOS refused, allow it under System Settings ›" \
        "Privacy & Security › Automation, then run this again." >&2
    exit 1
fi

# The disk's icon. It goes in after the layout: Finder's `update` deletes .VolumeIcon.icns and the custom icon flag.
cp "$BUILT/Contents/Resources/AppIcon.icns" "$MNT/.VolumeIcon.icns"
xcrun SetFile -a C "$MNT"

# Wait for Finder's .DS_Store, drop the fsevents log, and compress the image.
sync
i=0
while [ ! -s "$MNT/.DS_Store" ]; do
    i=$((i + 1))
    [ $i -le 20 ] || { echo "Finder didn't write $MNT/.DS_Store." >&2; exit 1; }
    sleep 0.5
done
rm -rf "$MNT/.fseventsd"
sync
i=0
until hdiutil detach "$DEV" -quiet; do
    i=$((i + 1))
    [ $i -le 5 ] || { hdiutil detach "$DEV" -force -quiet; break; }
    sleep 2
done
trap - EXIT
hdiutil convert "$RW" -format UDZO -imagekey zlib-level=9 -ov -o "$DMG" -quiet
rm -f "$RW"

# Signed, notarized and stapled like the app.
codesign --sign "Developer ID Application" --timestamp "$DMG"
if $NOTARIZE; then
    xcrun notarytool submit "$DMG" --keychain-profile "$PROFILE" --wait
    xcrun stapler staple "$DMG"
    spctl --assess --type open --context context:primary-signature -vv "$DMG"
fi
echo "Ready: $ZIP $DMG"
