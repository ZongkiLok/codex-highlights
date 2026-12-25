#!/bin/bash
set -eu
cd "$(dirname "$0")"
out=${1:-"$PWD/build"}
mkdir -p "$out"
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
./build.sh "$stage/Codex 阅读中心.app"
cp "安装说明.txt" "Install Dependencies.command" requirements.txt LICENSE "$stage/"
target="$out/readingcenter-1.0.5-macos-$(uname -m).dmg"
hdiutil create -volname 'Codex 阅读中心 1.0.5' -srcfolder "$stage" -format UDZO "$target"
hdiutil verify "$target"
