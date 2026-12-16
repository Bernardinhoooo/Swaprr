#!/bin/bash
# Builds the app and packs it into build/Swaprr-<version>.dmg, ready to share.
set -euo pipefail
cd "$(dirname "$0")/.."

scripts/build-app.sh
VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Resources/Info.plist)"
DMG="build/Swaprr-$VERSION.dmg"
VOL="Swaprr"
WORK="$(mktemp -d)"
STAGE="$WORK/stage"
trap 'hdiutil detach "/Volumes/$VOL" -quiet 2>/dev/null || true; rm -rf "$WORK"' EXIT

echo "→ A preparar o instalador…"
mkdir -p "$STAGE/.background"
cp -R build/Swaprr.app "$STAGE/"
ln -s /Applications "$STAGE/Aplicações"

swiftc -O scripts/dmg-background.swift -o "$WORK/dmg-background" 2>/dev/null
"$WORK/dmg-background" "$WORK"
tiffutil -cathidpicheck "$WORK/background.png" "$WORK/background@2x.png" -out "$STAGE/.background/background.tiff" >/dev/null 2>&1

# Volume icon = app icon
cp Resources/AppIcon.icns "$STAGE/.VolumeIcon.icns"

hdiutil detach "/Volumes/$VOL" -quiet 2>/dev/null || true
hdiutil create -quiet -srcfolder "$STAGE" -volname "$VOL" -fs HFS+ -format UDRW -ov "$WORK/rw.dmg"
hdiutil attach -quiet -nobrowse -noautoopen "$WORK/rw.dmg" -mountpoint "/Volumes/$VOL"
SetFile -a C "/Volumes/$VOL" 2>/dev/null || true

# Window layout: app on the left, Aplicações on the right, arrow in between.
if ! timeout 60 osascript <<APPLESCRIPT >/dev/null 2>&1
tell application "Finder"
  tell disk "$VOL"
    open
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    set bounds of container window to {200, 120, 840, 548}
    set opts to icon view options of container window
    set arrangement of opts to not arranged
    set icon size of opts to 112
    set text size of opts to 13
    set background picture of opts to file ".background:background.tiff"
    set position of item "Swaprr.app" to {160, 190}
    set position of item "Aplicações" to {480, 190}
    close
    open
    update without registering applications
    delay 1
    close
  end tell
end tell
APPLESCRIPT
then
  echo "  (aviso: o Finder não deixou arrumar a janela; o instalador funciona na mesma)"
fi

sync
hdiutil detach "/Volumes/$VOL" -quiet
rm -f "$DMG"
hdiutil convert -quiet "$WORK/rw.dmg" -format UDZO -imagekey zlib-level=9 -o "$DMG"
echo "✓ $DMG ($(du -h "$DMG" | cut -f1))"
