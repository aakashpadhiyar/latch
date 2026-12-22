#!/bin/sh
# Builds build/Latch-<version>.dmg: Latch.app + Applications shortcut, drag-to-install layout.
set -e
cd "$(dirname "$0")"
./build.sh
VER=$(plutil -extract CFBundleShortVersionString raw Info.plist)
OUT=build/Latch-$VER.dmg RW=build/latch-rw.dmg STAGE=build/dmg VOL="Latch"
rm -rf $STAGE $OUT $RW && mkdir -p $STAGE/.background
cp -R build/Latch.app $STAGE/
ln -s /Applications $STAGE/Applications
# Background at 1x and 2x in one TIFF, so it stays sharp on Retina displays.
sed "s/LATCH VERSION/LATCH $VER/" assets/dmg-background.svg > build/dmg-background.svg
swift assets/svg2png.swift build/dmg-background.svg build/dmg-bg.png 640 400
swift assets/svg2png.swift build/dmg-background.svg build/dmg-bg@2x.png 1280 800
tiffutil -cathidpicheck build/dmg-bg.png build/dmg-bg@2x.png -out $STAGE/.background/background.tiff 2>/dev/null

hdiutil create -quiet -volname "$VOL" -srcfolder $STAGE -fs HFS+ -format UDRW -ov $RW
DEV=$(hdiutil attach -readwrite -noverify -noautoopen $RW | awk '/Apple_HFS/ {print $1}')
MNT="/Volumes/$VOL"
# Finder window layout (icon positions, background). Needs Automation access for Finder; skipped if denied.
osascript <<OSA || echo "note: Finder layout skipped (no Automation permission); DMG still works"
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
    set position of item "Latch.app" of container window to {170, 210}
    set position of item "Applications" of container window to {470, 210}
    update without registering applications
    delay 1
    close
  end tell
end tell
OSA
chflags hidden "$MNT/.background" 2>/dev/null || true
sync
hdiutil detach -quiet "$DEV"
hdiutil convert -quiet $RW -format UDZO -imagekey zlib-level=9 -o $OUT
rm -f $RW
echo "Built $OUT ($(du -h $OUT | cut -f1))"
