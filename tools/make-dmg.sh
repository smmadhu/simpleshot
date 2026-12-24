#!/bin/zsh
# Packages SimpleShot.app into a drag-to-install DMG: a styled window with the app on the left,
# an Applications shortcut on the right, a blue arrow between them, and the app icon as the
# volume icon. Signs the DMG when a Developer ID Application identity is available.
#
# Usage: tools/make-dmg.sh [path/to/SimpleShot.app]   (default ~/Applications/SimpleShot.app)
#        SIGN_IDENTITY="Developer ID Application: …" tools/make-dmg.sh
# Output: dist/SimpleShot-<version>.dmg
#
# The window layout is written by Finder through AppleScript. The first run asks to allow your
# terminal to control Finder (System Settings > Privacy & Security > Automation).
set -euo pipefail
here=${0:A:h:h}
name="SimpleShot"
app=${1:-$HOME/Applications/$name.app}
[[ -d $app ]] || { echo "make-dmg: no app at $app (run ./build.sh first)" >&2; exit 1; }

version=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$app/Contents/Info.plist")
dist="$here/dist"
out="$dist/$name-$version.dmg"
volume="$name"
win_w=660; win_h=420

if [[ -d "/Volumes/$volume" ]]; then
  echo "make-dmg: /Volumes/$volume is already mounted; eject it first (hdiutil detach \"/Volumes/$volume\")." >&2
  exit 1
fi

work=$(mktemp -d "${TMPDIR:-/tmp}/simpleshot-dmg.XXXXXX")
mount_dir=""
cleanup() {
  [[ -n $mount_dir && -d $mount_dir ]] && hdiutil detach "$mount_dir" -quiet -force 2>/dev/null || true
  rm -rf "$work"
}
trap cleanup EXIT

# 1. Background picture (1× + 2× in one TIFF so Retina screens get the sharp one).
echo "make-dmg: drawing background"
swift "$here/tools/dmg-background.swift" "$work/bg.png" 1 "$version"
swift "$here/tools/dmg-background.swift" "$work/bg@2x.png" 2 "$version"

# 2. Staging folder: app, Applications shortcut, hidden background.
stage="$work/stage"
mkdir -p "$stage/.background"
ditto "$app" "$stage/$name.app"
ln -s /Applications "$stage/Applications"
tiffutil -cathidpicheck "$work/bg.png" "$work/bg@2x.png" -out "$stage/.background/background.tiff" >/dev/null 2>&1

# 3. Writable image, mounted where Finder can see it.
size_mb=$(( $(du -sm "$stage" | cut -f1) + 20 ))
hdiutil create -quiet -srcfolder "$stage" -volname "$volume" -fs HFS+ \
  -format UDRW -size "${size_mb}m" "$work/rw.dmg"
mount_dir=$(hdiutil attach "$work/rw.dmg" -readwrite -noverify -noautoopen 2>/dev/null \
  | awk -F '\t' '/\/Volumes\// { print $NF; exit }')
[[ -d $mount_dir ]] || { echo "make-dmg: could not mount the image" >&2; exit 1; }

# 4. Window layout. Finder coordinates are icon centers, top-left origin; the window's content
#    area is exactly the background picture (bounds add the 28 pt title bar).
echo "make-dmg: laying out the window (Finder)"
left=200; top=140
layout_window() {
osascript <<APPLESCRIPT
tell application "Finder"
  tell disk "$volume"
    open
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    set sidebar width of container window to 0
    set the bounds of container window to {$left, $top, $(( left + win_w )), $(( top + win_h + 28 ))}
    set opts to the icon view options of container window
    set arrangement of opts to not arranged
    set icon size of opts to 128
    set text size of opts to 13
    set shows item info of opts to false
    set shows icon preview of opts to true
    set background picture of opts to file ".background:background.tiff"
    set position of item "$name.app" of container window to {170, 215}
    set position of item "Applications" of container window to {490, 215}
    close
    open
    update without registering applications
    delay 2
    close
  end tell
end tell
APPLESCRIPT
}
# Finder on a fresh CI machine can time out on its first Apple event; try once more.
layout_window || { echo "make-dmg: Finder layout failed, retrying" >&2; sleep 5; layout_window; }

# Finder writes .DS_Store lazily; wait for it, then lock the layout down.
for _ in {1..20}; do [[ -f "$mount_dir/.DS_Store" ]] && break; sleep 0.5; done
[[ -f "$mount_dir/.DS_Store" ]] || echo "make-dmg: warning: Finder did not save the layout (.DS_Store missing)" >&2
# Volume icon last: Finder drops .VolumeIcon.icns while it saves the window layout.
icns="$app/Contents/Resources/AppIcon.icns"
if [[ -f $icns ]]; then
  cp "$icns" "$mount_dir/.VolumeIcon.icns"
  SetFile -a C "$mount_dir"
fi
rm -rf "$mount_dir/.fseventsd" "$mount_dir/.Trashes" 2>/dev/null || true
chmod -Rf go-w "$mount_dir" 2>/dev/null || true
sync
hdiutil detach "$mount_dir" -quiet || hdiutil detach "$mount_dir" -quiet -force
mount_dir=""

# 5. Compressed, read-only final image.
mkdir -p "$dist"
rm -f "$out"
hdiutil convert -quiet "$work/rw.dmg" -format UDZO -imagekey zlib-level=9 -o "$out"

# 6. Sign when a Developer ID identity exists (notarize afterwards for public downloads).
identity="${SIGN_IDENTITY:-}"
if [[ -z $identity ]]; then
  identity=$(security find-identity -v -p codesigning 2>/dev/null \
    | grep -m1 -o '"Developer ID Application: [^"]*"' | tr -d '"' || true)
fi
if [[ $identity == "Developer ID Application:"* ]]; then
  codesign --force --sign "$identity" --timestamp "$out"
  echo "make-dmg: signed with $identity (next: notarize + staple)"
else
  echo "make-dmg: not signed (no Developer ID Application identity); fine for local testing only"
fi

echo "make-dmg: $out ($(du -h "$out" | cut -f1 | tr -d ' '))"
