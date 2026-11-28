#!/bin/sh
# Builds the last commit (not the working tree), signed with Developer ID, notarizes and staples it, and writes
# build/dist/Slide-<version>.zip ready for a GitHub release. Needs the `notary` notarytool profile for team
# PH3V9JYRDW (xcrun notarytool store-credentials notary …).
set -eu

cd "$(dirname "$0")/.."
SRC=build/release-src
BUILT=$SRC/build/Build/Products/Release/Slide.app
PROFILE=${NOTARY_PROFILE:-notary}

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
xcrun notarytool submit "$ZIP" --keychain-profile "$PROFILE" --wait
xcrun stapler staple "$BUILT"
rm -f "$ZIP"
ditto -c -k --keepParent "$BUILT" "$ZIP"

spctl --assess --type execute -vv "$BUILT"

# The DMG: the stapled app next to an /Applications link, itself signed, notarized and stapled.
DMG=build/dist/Slide-$VERSION.dmg
STAGE=build/dmg-stage
rm -rf "$STAGE" "$DMG"
mkdir -p "$STAGE"
ditto "$BUILT" "$STAGE/Slide.app"
ln -s /Applications "$STAGE/Applications"
hdiutil create -volname Slide -srcfolder "$STAGE" -fs HFS+ -format UDZO -ov "$DMG" -quiet
codesign --sign "Developer ID Application" --timestamp "$DMG"
xcrun notarytool submit "$DMG" --keychain-profile "$PROFILE" --wait
xcrun stapler staple "$DMG"
spctl --assess --type open --context context:primary-signature -vv "$DMG"
echo "Ready: $ZIP $DMG"
