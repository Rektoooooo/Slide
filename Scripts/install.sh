#!/bin/sh
# Builds the last commit (not the working tree) and installs it to /Applications. Accessibility permission is
# tied to the signature, so updates signed by the same team keep it.
set -eu

cd "$(dirname "$0")/.."
APP=/Applications/Slide.app
SRC=build/install-src
BUILT=$SRC/build/Build/Products/Release/Slide.app

rm -rf "$SRC"
mkdir -p "$SRC"
git archive HEAD | tar -x -C "$SRC"
echo "Building $(git rev-parse --short HEAD)…"
(cd "$SRC" && xcodegen generate --quiet && xcodebuild -project Slide.xcodeproj -scheme Slide -configuration Release \
    -derivedDataPath build -destination 'platform=macOS,arch=arm64' build -quiet)

pkill -f "^$APP/Contents/MacOS/Slide$" 2>/dev/null || true
sleep 1

rm -rf "$APP"
ditto "$BUILT" "$APP"
open "$APP"
