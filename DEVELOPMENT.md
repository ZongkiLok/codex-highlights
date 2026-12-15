# Development

- `main.swift` implements the AppKit menu, Accessibility selection bridge, WKWebView host, local thread reading, storage and export.
- `UI/app.js` implements the reader, CSS Custom Highlight ranges, anchoring, filters, annotation editor and Markdown generation.
- `Icon/Icon.swift` draws the icon. Run it in the Icon directory and use `iconutil -c icns Highlights.iconset` to rebuild the icon.

## Checks on macOS

```sh
./build.sh "$PWD/build/Codex Highlights.app"
bash tests/storage.sh
```

The storage check runs in a temporary directory and exercises repeat export, user edits, backup, restore and incompatible versions.

Optional reader tests require Node.js and Playwright. They use a test bridge and a local fixture. No Codex account or conversation is needed.

```sh
npm install --no-save --no-package-lock playwright
npx playwright install chromium
node tests/reader.cjs
```

To use an existing Chromium-based browser, set `CH_BROWSER` to its executable path. Screenshots and sample exports go to the ignored `test-output/` directory. These tests do not grant macOS permissions or validate live desktop integration.

## Bundled dependencies

| Library | Version | Vendored file | License |
| --- | --- | --- | --- |
| [Marked](https://github.com/markedjs/marked) | 17.0.6 | UI/marked.umd.js | [MIT and notices](UI/Marked-LICENSE.md) |
| [DOMPurify](https://github.com/cure53/DOMPurify) | 3.5.1 | UI/purify.min.js | [Apache-2.0](UI/LICENSE) or [MPL-2.0](UI/LICENSE-MPL) |

The reader uses local copies so it can render offline. Keep the license files with these assets. Use synthetic examples in issues, tests and pull requests.
