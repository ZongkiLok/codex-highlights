#!/bin/bash
set -eu
cd "$(dirname "$0")"
envdir="$HOME/Library/Application Support/Codex Highlights/reader-env"
python3 -m venv "$envdir"
"$envdir/bin/python3" -m pip install -r requirements.txt
"$envdir/bin/python3" -c 'import bs4, markdownify, PIL, zstandard; print("阅读组件已就绪，请重新打开阅读中心。")'
