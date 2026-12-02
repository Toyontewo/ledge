#!/bin/zsh
# Packages Ledge into a disk image for sharing:
#   scripts/make-dmg.sh   -> build/Ledge-<version>.dmg
# The window shows Ledge.app next to an Applications shortcut, so people drag one onto the other.
# The app is ad-hoc signed, not notarized: the first open needs System Settings > Privacy & Security
# > Open Anyway (see the help page). Uses only tools that ship with macOS.
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION=$(cat VERSION 2>/dev/null || echo "0.1.0")
DMG="build/Ledge-${VERSION}.dmg"
STAGE=build/dmg

scripts/build-app.sh --universal

echo "› Staging"
rm -rf "$STAGE" "$DMG"
mkdir -p "$STAGE"
cp -R build/Ledge.app "$STAGE/"
ln -s /Applications "$STAGE/Applications"

echo "› Creating $DMG"
hdiutil create -volname "Ledge" -srcfolder "$STAGE" -fs HFS+ -format UDZO -imagekey zlib-level=9 -ov "$DMG" >/dev/null
rm -rf "$STAGE"
hdiutil verify "$DMG" >/dev/null

echo "✓ $DMG  ($(du -h "$DMG" | cut -f1 | tr -d ' '))"
echo "  sha256 $(shasum -a 256 "$DMG" | cut -d' ' -f1)"
echo "  architectures: $(lipo -archs build/Ledge.app/Contents/MacOS/Ledge)"
