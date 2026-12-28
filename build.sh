#!/bin/sh
# Builds build/Thinglet.app for this Mac. For a download that runs on every Mac:
#   ARCHS="arm64 x86_64" ./build.sh
set -e
cd "$(dirname "$0")"
ARCHS=${ARCHS:-$(uname -m)}
set --
for ARCH in $ARCHS; do
  BUILD="swift build -c release --scratch-path .build/app --triple $ARCH-apple-macosx14.0"
  $BUILD
  set -- "$@" "$($BUILD --show-bin-path)/Thinglet"
done
APP=build/Thinglet.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
lipo -create "$@" -output "$APP/Contents/MacOS/Thinglet"
cp Info.plist "$APP/Contents/"
cp Icon/AppIcon.icns "$APP/Contents/Resources/"
# A certificate keeps the app's identity, and with it the macOS permissions, across builds.
IDENTITY=$(security find-certificate -c "Thinglet Signing" -Z 2>/dev/null | awk '/SHA-1/{print $3; exit}')
codesign --force --sign "${IDENTITY:--}" "$APP"
echo "Built $APP"
