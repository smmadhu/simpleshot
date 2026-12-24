#!/bin/zsh
# Builds SimpleShot and installs it to ~/Applications/SimpleShot.app.
# Build products live in ~/Library/Developer/SimpleShot, outside the repo.
#
# Usage: ./build.sh            release build, install
#        ./build.sh --debug    debug build, install
#        ./build.sh --open     install, then quit the running copy and open the new one
#        ./build.sh --dmg      install, then package dist/SimpleShot-<version>.dmg (tools/make-dmg.sh)
set -euo pipefail
here=${0:A:h}
name="SimpleShot"
scratch="$HOME/Library/Developer/$name/build"
config=release
[[ " $* " == *" --debug "* ]] && config=debug

# Sign with your Apple Development certificate when you have one.
# Otherwise sign ad hoc, which is fine for your own Mac.
identity="${SIGN_IDENTITY:-}"
if [[ -z "$identity" ]]; then
  identity=$(security find-identity -v -p codesigning 2>/dev/null | grep -m1 -o '"Apple Development: [^"]*"' | tr -d '"' || true)
fi
[[ -n "$identity" ]] || identity=-

build_log=$(mktemp)
build_ok=1
swift build -c "$config" --package-path "$here" --scratch-path "$scratch" > "$build_log" 2>&1 || build_ok=0
grep -E "error|warning|Build complete" "$build_log" | grep -v "^\[" || true
rm -f "$build_log"
[[ "$build_ok" == 1 ]] || { echo "build failed"; exit 1; }
bin="$scratch/$config/$name"
[[ -x "$bin" ]] || { echo "build failed"; exit 1; }
# swift build can report success while an edited file failed to compile. Catch that.
stale=$(find "$here/Sources" -name '*.swift' -newer "$bin" | head -1)
if [[ -n "$stale" ]]; then
  echo "build failed: binary is older than $stale"
  swift build -c $config --package-path "$here" --scratch-path "$scratch" 2>&1 | grep -E "error" | head -20
  exit 1
fi

app="$HOME/Applications/$name.app"
mkdir -p "$HOME/Applications"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$bin" "$app/Contents/MacOS/$name"
cp "$here/Resources/Info.plist" "$app/Contents/Info.plist"
# The icon: generated on first build if missing.
if [[ ! -f "$here/Resources/AppIcon.icns" ]]; then
  swift "$here/tools/make_icon.swift" "$here/Resources/AppIcon.icns"
fi
cp "$here/Resources/AppIcon.icns" "$app/Contents/Resources/AppIcon.icns"
cp -R "$here/Resources/Fonts" "$app/Contents/Resources/Fonts"
xattr -cr "$app"
codesign --force --sign "$identity" --identifier com.smmadhu.simpleshot "$app" 2>&1 | grep -v "replacing existing signature" || true
echo "installed $app (signed: ${identity})"

if [[ " $* " == *" --dmg "* ]]; then
  "$here/tools/make-dmg.sh" "$app"
fi

if [[ " $* " == *" --open "* ]]; then
  osascript -e "quit app \"$name\"" 2>/dev/null || true
  sleep 0.5
  open "$app"
fi
