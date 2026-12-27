#!/bin/bash
# Packs build/TameCPU.app into build/TameCPU-<version>.dmg. Run ./build.sh first.
# Uses dmgbuild (https://pypi.org/project/dmgbuild/), installed into a temporary folder.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

APP=build/TameCPU.app
DMG="build/TameCPU-$(plutil -extract CFBundleShortVersionString raw "$APP/Contents/Info.plist").dmg"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

swiftc Tools/make-dmg-background.swift -o "$TMP/draw"
"$TMP/draw" "$TMP/bg.png" 1
"$TMP/draw" "$TMP/bg@2x.png" 2
tiffutil -cathidpicheck "$TMP/bg.png" "$TMP/bg@2x.png" -out "$TMP/bg.tiff" >/dev/null 2>&1

python3 -m venv "$TMP/venv"
"$TMP/venv/bin/pip" install --quiet --disable-pip-version-check dmgbuild==1.6.5
rm -f "$DMG"
"$TMP/venv/bin/dmgbuild" -s Tools/dmg-settings.py -D app="$APP" -D icon="$APP/Contents/Resources/TameCPU.icns" \
  -D background="$TMP/bg.tiff" TameCPU "$DMG" >/dev/null
codesign --force --sign - "$DMG"
echo "==> Done: $DMG"
