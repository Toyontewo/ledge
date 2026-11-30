#!/bin/zsh
# Builds Ledge.app with only the Xcode Command Line Tools.
#   scripts/build-app.sh            -> build/Ledge.app
#   scripts/build-app.sh --install  -> also copies to ~/Applications and relaunches
set -euo pipefail
cd "$(dirname "$0")/.."

APP=build/Ledge.app
VERSION=$(cat VERSION 2>/dev/null || echo "0.1.0")
BUILD_NUMBER=$(git rev-list --count HEAD 2>/dev/null || echo 1)

echo "› Compiling (release)"
swift build -c release --product Ledge 2>&1 | grep -vE "ld: warning: search path" || true
BIN=$(swift build -c release --product Ledge --show-bin-path)/Ledge
[[ -x "$BIN" ]] || { echo "Build failed"; exit 1; }

echo "› Assembling $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Ledge"

if [[ ! -f build/AppIcon.icns ]]; then
  echo "› Drawing app icon"
  rm -rf build/AppIcon.iconset
  swift scripts/make-icon.swift build/AppIcon.iconset >/dev/null
  iconutil -c icns build/AppIcon.iconset -o build/AppIcon.icns
fi
cp build/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Ledge</string>
  <key>CFBundleDisplayName</key><string>Ledge</string>
  <key>CFBundleIdentifier</key><string>xyz.toyontewo.ledge</string>
  <key>CFBundleExecutable</key><string>Ledge</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>${VERSION}</string>
  <key>CFBundleVersion</key><string>${BUILD_NUMBER}</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>LSMinimumSystemVersion</key><string>15.0</string>
  <key>LSUIElement</key><true/>
  <key>LSApplicationCategoryType</key><string>public.app-category.productivity</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSRemindersFullAccessUsageDescription</key>
  <string>Ledge shows and edits your Apple Reminders so tasks stay in sync with your iPhone.</string>
  <key>NSRemindersUsageDescription</key>
  <string>Ledge shows and edits your Apple Reminders so tasks stay in sync with your iPhone.</string>
</dict>
</plist>
PLIST

echo "› Signing (ad-hoc, for this Mac)"
codesign --force --sign - --timestamp=none "$APP"
codesign --verify "$APP"

if [[ "${1:-}" == "--install" ]]; then
  DEST="$HOME/Applications/Ledge.app"
  mkdir -p "$HOME/Applications"
  pkill -x Ledge 2>/dev/null || true
  rm -rf "$DEST"
  cp -R "$APP" "$DEST"
  open "$DEST"
  echo "✓ Installed and launched $DEST"
else
  echo "✓ Built $APP  (run: open $APP)"
fi
