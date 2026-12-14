#!/bin/zsh
set -euo pipefail

cd "$(dirname "$0")/.."

CONFIG="${1:-release}"
APP="build/SimpleShot.app"
BIN=".build/${CONFIG}/SimpleShot"

echo "Building ${CONFIG}…"
swift build -c "${CONFIG}"

echo "Assembling ${APP}…"
rm -rf "${APP}"
mkdir -p "${APP}/Contents/MacOS" "${APP}/Contents/Resources"

cp "${BIN}" "${APP}/Contents/MacOS/SimpleShot"
cp Resources/Info.plist "${APP}/Contents/Info.plist"

if [[ ! -f Resources/AppIcon.icns ]]; then
    echo "Generating app icon…"
    swift scripts/make_icon.swift Resources/AppIcon.icns
fi

cp Resources/AppIcon.icns "${APP}/Contents/Resources/AppIcon.icns"
cp -R Resources/Fonts "${APP}/Contents/Resources/Fonts"
chmod +x "${APP}/Contents/MacOS/SimpleShot"

echo "Signing (ad-hoc)…"
codesign --force --sign - --identifier app.simpleshot.SimpleShot "${APP}"

echo
echo "Built ${APP}"
echo "Run: open ${APP}"
