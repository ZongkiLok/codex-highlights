# Development

## macOS

Install Xcode command line tools and Python 3.9+. The dependency installer creates a dedicated virtual environment in the app data directory. The Mac app falls back to /usr/bin/python3 when the environment is absent.

```sh
./Install\ Dependencies.command
./build.sh "$PWD/build/Codex 阅读中心.app"
./package-dmg.sh
bash tests/storage.sh
PY="$HOME/Library/Application Support/Codex Highlights/reader-env/bin/python3"
"$PY" -B tests/wechat.py
"$PY" -B tests/cloud_roundtrip.py
npm install --no-save --no-package-lock playwright
npx playwright install chromium
mkdir -p test-results
node tests/reader.cjs
```

The DMG targets the builder's architecture. The app is ad hoc signed. Use CH_BROWSER to select an existing Chromium executable for reader tests. These synthetic tests cover selection, anchoring, storage, export and the local sync protocol. They do not exercise Google servers or user accounts.

## Android

Use JDK 17, Android SDK 35 and the included Gradle wrapper.

```sh
cd android
./gradlew :app:testDebugUnitTest :app:assembleDebug
```

A signed release requires APK_SIGNING_PROPERTIES pointing to an external Java properties file with storeFile, storePassword, keyAlias and keyPassword. Keep the file and keystore outside the repository. Run `:app:testReleaseUnitTest :app:lintRelease :app:assembleRelease`. A different signing key cannot update the distributed APK in place.

For independent Google login, use your own application ID and signing certificate. Enable Drive API in your Google Cloud project, configure the consent screen, register an Android OAuth client for that package and certificate SHA-1, then configure test users or complete the required publication process. The app requests drive.file via Play services. Do not embed account names, client secrets or tokens. Another Cloud project will not automatically inherit the original project's Drive grants or private app properties.

## Data flow

Mac sync.py writes the ZIP snapshot in place to preserve Drive file identity. Android Drive.java owns the JSON journal. Each client reads the other file. UID timestamps and acknowledgements prevent stale edits from resurrecting deleted notes. Android schedules writes after edits, checks on resume and uses JobScheduler for background retries. The Mac watches source changes and periodically reconciles. Keep the original account and files when upgrading.

## Bundled dependencies

| Library | Version | Vendored file | License |
| --- | --- | --- | --- |
| [Marked](https://github.com/markedjs/marked) | 17.0.6 | UI/marked.umd.js | [MIT and notices](UI/Marked-LICENSE.md) |
| [DOMPurify](https://github.com/cure53/DOMPurify) | 3.5.1 | UI/purify.min.js | [Apache-2.0](UI/LICENSE) or [MPL-2.0](UI/LICENSE-MPL) |

The reader uses local copies so it can render offline. Keep the license files with these assets. Use synthetic examples in issues, tests and pull requests.
