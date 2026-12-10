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

# Quit it properly first: on quit, Slide switches AirPods' High Stereo back off if it switched it on. pkill skips
# that, so it's only the fallback.
if pgrep -f "^$APP/Contents/MacOS/Slide" >/dev/null; then
    osascript -e 'tell application id "dev.sebkucera.Slide" to quit' >/dev/null 2>&1 || true
    for _ in 1 2 3 4 5 6 7 8 9 10; do
        pgrep -f "^$APP/Contents/MacOS/Slide" >/dev/null || break
        sleep 0.5
    done
fi
pkill -f "^$APP/Contents/MacOS/Slide" 2>/dev/null || true
sleep 1

rm -rf "$APP"
ditto "$BUILT" "$APP"
open "$APP"
