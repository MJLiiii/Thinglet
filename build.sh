#!/bin/sh
# Builds build/Thinglet.app
set -e
cd "$(dirname "$0")"
swift build -c release --scratch-path .build/app
APP=build/Thinglet.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/app/release/Thinglet "$APP/Contents/MacOS/"
cp Info.plist "$APP/Contents/"
cp Icon/AppIcon.icns "$APP/Contents/Resources/"
# A certificate keeps the app's identity, and with it the macOS permissions, across builds.
IDENTITY=$(security find-certificate -c "Thinglet Signing" -Z 2>/dev/null | awk '/SHA-1/{print $3; exit}')
codesign --force --sign "${IDENTITY:--}" "$APP"
echo "Built $APP"
