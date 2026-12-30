#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
app="$HOME/Applications/Codex 阅读中心.app"
mkdir -p "$HOME/Applications"
stage=$(mktemp -d "$HOME/Applications/.reader-XXXXXXXX")
./build.sh "$stage/Reader.app"
codesign --verify --strict "$stage/Reader.app"
if [[ -e "$app" ]]; then
  backup="${CH_BACKUP_DIR:-$HOME/Library/Application Support/Codex Highlights/Backups/$(date +%Y%m%d-%H%M%S)}"
  mkdir -p "$backup"
  [[ ! -e "$backup/Previous.app" ]] || exit 1
  swift - "$app" <<'SWIFT'
import Cocoa
for app in NSRunningApplication.runningApplications(withBundleIdentifier:"local.codex.highlights")
where app.bundleURL?.path == CommandLine.arguments[1] {
  guard app.terminate() else {exit(1)}
  for _ in 0..<60 where !app.isTerminated {RunLoop.current.run(until:Date(timeIntervalSinceNow:0.1))}
  if !app.isTerminated {exit(1)}
}
SWIFT
  mv "$app" "$backup/Previous.app"
fi
if ! mv "$stage/Reader.app" "$app"; then
  if [[ -n "${backup:-}" ]]; then mv "$backup/Previous.app" "$app"; fi
  exit 1
fi
rmdir "$stage"
open -n "$app" --args "$@"
