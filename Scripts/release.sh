#!/bin/bash
# Builds the app for both architectures and packs it into build/Longset.dmg.
# Needs Xcode and uv or pipx, one of them fetches dmgbuild.
set -euo pipefail
cd "$(dirname "$0")/.."
# An SDK set for another toolchain breaks the build.
unset SDKROOT

DMGBUILD="dmgbuild==1.6.5"
DERIVED="build/release"
APP="$DERIVED/Build/Products/Release/Longset.app"
DMG="build/Longset.dmg"

echo "Testing"
Tests/run.sh

echo "Building"
xcodebuild -project Longset.xcodeproj -scheme Longset -configuration Release \
    -destination "generic/platform=macOS" -derivedDataPath "$DERIVED" -quiet \
    ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO clean build

VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$APP/Contents/Info.plist")"
# In CI the tag has to be the version it was put on.
if [ -n "${TAG:-}" ] && [ "$TAG" != "v$VERSION" ]; then
    echo "The tag is $TAG, the app is $VERSION" >&2
    exit 1
fi
codesign --verify --deep --strict "$APP"
for arch in arm64 x86_64; do lipo "$APP/Contents/MacOS/Longset" -verify_arch "$arch"; done

echo "Packing"
rm -f "$DMG"
if command -v uvx >/dev/null; then RUN=(uvx --from "$DMGBUILD" dmgbuild); else RUN=(pipx run "$DMGBUILD"); fi
"${RUN[@]}" -s Scripts/dmg/settings.py -D app="$APP" -D here=Scripts/dmg "Longset" "$DMG"
hdiutil verify -quiet "$DMG"

echo "Longset $VERSION: $DMG, $(du -h "$DMG" | cut -f1 | tr -d ' ')"
