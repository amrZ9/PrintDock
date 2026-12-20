#!/bin/bash
# Builds PrintDock.app (universal: Apple Silicon + Intel) and a DMG into ./dist
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="${1:-1.0.0}"
BUILD="$(date +%Y%m%d%H%M)"
APP="dist/PrintDock.app"
DMG="dist/PrintDock-$VERSION.dmg"

echo "▸ Compiling (universal)…"
swift build -c release --arch arm64 --arch x86_64
BIN="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)/PrintDock"

echo "▸ Assembling app bundle…"
rm -rf dist && mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/PrintDock"
sed -e "s/__VERSION__/$VERSION/" -e "s/__BUILD__/$BUILD/" Resources/Info.plist > "$APP/Contents/Info.plist"

echo "▸ Drawing icon…"
ICONSET="$(mktemp -d)/AppIcon.iconset"
swift scripts/make_icon.swift "$ICONSET"
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

echo "▸ Signing (ad-hoc)…"
codesign --force --deep --sign - "$APP"

echo "▸ Making DMG…"
STAGE="$(mktemp -d)"
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
hdiutil create -volname "PrintDock" -srcfolder "$STAGE" -ov -format UDZO "$DMG" >/dev/null

echo "✓ $APP"
echo "✓ $DMG"
