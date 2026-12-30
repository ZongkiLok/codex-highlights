# Codex Reading Center

[Mac 1.0.6 · DMG](https://github.com/ZongkiLok/codex-highlights/releases/tag/v1.0.6) · [Android 1.0.5 · APK](https://github.com/ZongkiLok/codex-highlights/releases/tag/v1.0.5) · [中文](README.md) · [Build and test](DEVELOPMENT.md)

Read local Codex conversations and saved WeChat articles, highlight passages, annotate, bookmark and export Markdown. Both apps follow the system appearance. The Mac selection bridge is optional. Persistent highlights appear in the separate reading window.

**Mac 1.0.6** opens conversations split across active and archived logs, merges segments in time order and removes duplicate messages. Run Install Dependencies.command from the DMG for zstandard support when reading compressed logs.

The Android app supports offline articles, ZIP import and directly authorized Drive access. **The distributed Google OAuth client is restricted to approved test users.** The Mac DMG uses an ad hoc signature and is not notarized. Use macOS 15+ on Apple Silicon. Install Python dependencies from the DMG for article collection and Drive sync. Android requires API 28+ and a modern WebView.

Sign into the same account on Android and in Google Drive for desktop. On the Mac select the My Drive root from the menu bar and confirm the upload scope. This exports all readable local main conversations, including archives, saved articles and default-library notes in plaintext. Local conversations may span multiple Codex accounts. Automatic redaction is best effort. Keep both Drive folders private.

Android creates Codex 阅读中心同步 for the snapshot and mobile journal. Mac also exports Markdown under Codex 阅读中心. The phone can read existing content and save new articles and notes without a running Mac. New Mac content and Markdown regeneration require the Mac app and Drive to sync. Background updates may be delayed. Use one Mac and one phone. Back up files before switching accounts or uninstalling.

Independent community project. See [license](LICENSE) and [third-party notices](DEVELOPMENT.md).
