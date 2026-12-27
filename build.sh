#!/bin/bash
# Builds TameCPU.app. Needs only the Command Line Tools with the macOS 26 SDK or later.
# The native arm64 build is required: under Rosetta CPU time cannot be converted.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"

APP=build/TameCPU.app
TARGET=arm64-apple-macos26.0
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

echo "==> Compiling"
for f in Limiter/*.c; do
  clang -c -O2 -target "$TARGET" -Wno-deprecated-declarations "$f" -o "$TMP/$(basename "$f" .c).o"
done
swiftc -O -parse-as-library -swift-version 5 -target "$TARGET" \
  -import-objc-header Sources/Bridging.h \
  Sources/*.swift "$TMP"/*.o -o "$TMP/TameCPU"

echo "==> Packaging"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$TMP/TameCPU" "$APP/Contents/MacOS/"
cp Resources/Info.plist "$APP/Contents/"
cp -R Resources/*.png Resources/*.lproj "$APP/Contents/Resources/"
iconutil -c icns Resources/AppIcon.iconset -o "$APP/Contents/Resources/TameCPU.icns"
codesign --force --sign - "$APP"
echo "==> Done: $APP"
