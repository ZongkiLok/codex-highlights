#!/bin/bash
set -eu
tag=local.codex.highlights
p="$HOME/Library/LaunchAgents/$tag.plist"
if [ "${1:-}" = off ]; then
 launchctl bootout "gui/$UID/$tag" 2>/dev/null || true
 if [ -e "$p" ]; then mv -n "$p" "$p.disabled.$(date +%s)"; fi
 exit
fi
if [ ! -e "$p" ]; then
mkdir -p "$HOME/Library/LaunchAgents"
cat >"$p" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>Label</key><string>$tag</string>
<key>ProgramArguments</key><array><string>/usr/bin/open</string><string>-g</string><string>$HOME/Applications/Codex Highlights.app</string><string>--args</string><string>--quiet</string></array>
<key>RunAtLoad</key><true/>
</dict></plist>
PLIST
fi
plutil -lint "$p"
launchctl print "gui/$UID/$tag" >/dev/null 2>&1 || launchctl bootstrap "gui/$UID" "$p"
