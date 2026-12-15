# Codex Highlights

[简体中文](README.md) · [Development and tests](DEVELOPMENT.md)

A local-first macOS reading companion for Codex. Select text in the desktop client and choose a color. The companion opens a reading window where you can annotate the passage, find related notes and export Markdown for Obsidian.

**The five-color picker appears in Codex. Persistent highlights and the notes sidebar live in the separate reader.** This independent project is not affiliated with OpenAI. The interface is in Simplified Chinese.

![Reader with highlights, a selection toolbar and a notes sidebar](docs/reader.png)

## Install from source

Requires macOS 15+ and Apple Command Line Tools (`xcode-select --install`). Tested on Apple Silicon with macOS 27.3. The build uses Swift and bundled web assets. No Node.js runtime or AI API key is required.

```sh
git clone https://github.com/ZongkiLok/codex-highlights.git
cd codex-highlights
./build.sh
open "$HOME/Applications/Codex Highlights.app"
```

Try **试用练习页** for a sample or **选择对话** to open a local thread. Grant Accessibility access only if you want the in-client picker. Use the highlighter menu to pause integration. Optional login launch is controlled by `./login.sh` and `./login.sh off`.

## Reading and export

- Highlight, underline, tag, star or annotate passages. Search across threads and click a card to return to its context.
- The reader checks message identity, text, surrounding context and position. If a match is ambiguous, your note stays available for manual reattachment.
- Use **导出** for Markdown snapshots or choose an Obsidian vault containing `.obsidian`. Vault export writes all notes in the current library. Keep edits below `<!-- /CH-v1 -->`. Changes inside the generated section stop that file from being overwritten.

## Privacy and limits

The app reads the local Codex session index and the selected thread under `~/.codex/sessions/`. It stores excerpts, short context, anchors, settings and notes as plain text in `~/Library/Application Support/Codex Highlights/`. No automatic sync. Cloud storage may sync exported files. Select libraries manually when switching accounts. For strict separation use separate macOS users.

Local session formats and Accessibility support may change. Cloud-only threads may be unavailable. Refresh after streaming. The reader re-renders Markdown and may differ from the original layout. Back up notes before updating, quit and move the previous build aside. Removing the app leaves its data intact.

[MIT license](LICENSE) for original work. Vendored dependencies retain their own licenses.
