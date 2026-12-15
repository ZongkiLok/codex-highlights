#!/bin/bash
set -eu
cd "$(dirname "$0")"
app="${1:-$HOME/Applications/Codex Highlights.app}"
if [[ -e "$app" ]]; then
  echo "Target already exists. Choose a new output path or move the previous build first." >&2
  exit 1
fi
mkdir -p "$app/Contents/"{MacOS,Resources}
swiftc -swift-version 5 main.swift -o "$app/Contents/MacOS/Highlights"
cp Icon/Highlights.icns "$app/Contents/Resources/"
cp -R UI "$app/Contents/Resources/"
cat >"$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIconFile</key><string>Highlights.icns</string>
<key>CFBundleIdentifier</key><string>local.codex.highlights</string>
<key>CFBundleExecutable</key><string>Highlights</string>
<key>CFBundleName</key><string>Codex Highlights</string>
<key>CFBundleShortVersionString</key><string>1.0.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>LSUIElement</key><true/>
<key>LSMinimumSystemVersion</key><string>15.0</string>
</dict></plist>
PLIST
codesign --force --sign - "$app"
codesign --verify --strict "$app"
