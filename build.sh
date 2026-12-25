#!/bin/bash
set -eu
cd "$(dirname "$0")"
app="${1:-$HOME/Applications/Codex 阅读中心.app}"
if [ -e "$app" ]; then echo "目标已存在，请先备份并移走旧应用。"; exit 1; fi
mkdir -p "$app/Contents/"{MacOS,Resources}
swiftc -target "$(uname -m)-apple-macosx15.0" -O -file-prefix-map "$PWD"=. -swift-version 5 main.swift -o "$app/Contents/MacOS/Highlights"
cp collector.py articles.py sync.py Icon/Highlights.icns "$app/Contents/Resources/"
cp -R UI "$app/Contents/Resources/"
cat >"$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.codex.highlights</string>
<key>CFBundleExecutable</key><string>Highlights</string>
<key>CFBundleName</key><string>Codex 阅读中心</string>
<key>CFBundleShortVersionString</key><string>1.0.5</string>
<key>CFBundleIconFile</key><string>Highlights.icns</string>
<key>CFBundleVersion</key><string>5</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>LSUIElement</key><true/>
<key>LSMinimumSystemVersion</key><string>15.0</string>
</dict></plist>
PLIST
codesign --force --sign - "$app"
codesign --verify --strict "$app"
