# Translate

A small native Mac window for translation between Dutch, English, and Turkish, using Apple's installed on-device models.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/screenshot-dark.png">
    <img src="docs/screenshot-light.png" width="560" alt="Translate window: Dutch text above, its English translation in blue below, and a strip between them for choosing languages and swapping">
  </picture>
</p>

## Works completely offline

Translation runs entirely on your Mac. The app is sandboxed with **no network access at all** — it cannot connect to the internet even if it wanted to — so your text never leaves the machine. There are no accounts, no telemetry, no cloud fallback, and no saved history.

The only step that needs a connection is the one-time download of language packs, which you do in System Settings, outside the app. After that, it works on a plane, offline, or with Wi‑Fi turned off.

## Download

Grab **Translate.zip** from the [latest release](https://github.com/merteminoglu/OnDeviceTranslate/releases/latest), unzip it and move `Translate.app` to `/Applications`. It's a universal build for Apple Silicon and Intel, and needs macOS 26 or later.

Translate isn't notarized by Apple, so macOS blocks the first launch. To allow it, open **System Settings → Privacy & Security** and click **Open Anyway**. Or run:

```sh
xattr -dr com.apple.quarantine /Applications/Translate.app
```

Then install the language packs (see [Language packs](#language-packs)).

## Requirements

- macOS 26 or later.
- The selected languages’ translation packs installed on the Mac (Dutch, English, and Turkish are supported).
- Xcode 26 or later to build (Swift 6).

## Build and open

```sh
Scripts/build.sh                  # release by default; CONFIG=debug to override, UNIVERSAL=1 for arm64 + x86_64
Scripts/run.sh                    # build, quit the running copy, relaunch
Scripts/install.sh                # build and swap into /Applications
```

The build creates an ad hoc signed development app in `build/Translate.app` (the whole `build/` folder is disposable). No dependencies are downloaded. Open `Package.swift` in Xcode to edit or debug the sources. For the sandboxed app, use the build script: running the Swift package executable directly from Xcode does not apply the bundle's sandbox entitlements.

## Language packs

In **System Settings → General → Language & Region → Translation Languages**, download the languages you want to use: Dutch, English, and Turkish. Apple requires internet access for that setup step outside the app. Translate marks a language whose pack is missing and links to System Settings; when you return, it checks again and translates the text you left. Packs are shared with other apps on the Mac.

Translate itself uses `TranslationSession(installedSource:target:)`, which cannot request language downloads. Its App Sandbox entitlements grant no incoming or outgoing network access. There are no accounts, telemetry, cloud fallback, or saved translation history; text stays in memory until the window closes. Copy writes text to the normal macOS clipboard, which is managed by the system and other clipboard apps.

## Use

Type or paste into the top pane. The translation appears below after you pause for half a second, in the color of its language: orange for Dutch, blue for English, turquoise for Turkish. While a new translation is on its way the previous one stays visible, dimmed.

- **Languages:** pick the source and target in the strip between the panes. Choosing the language already used on the other side swaps the two.
- **Text size** follows the length of the text, from 56 points for a word to 17 for a long letter.
- **Wide window:** from 760 points wide, the panes sit side by side.
- **Compare:** point at a sentence to highlight its counterpart. If the engine merged sentences, the whole paragraph is highlighted instead.
- **Appearance** follows the system; override it in **View → Appearance**.

| Shortcut | Action |
| --- | --- |
| Hold ⌘ | Show shortcuts on the controls |
| ⌘1 ⌘2 ⌘3 | Translate to Dutch, English, Turkish |
| ⌥⌘1 ⌥⌘2 ⌥⌘3 | Translate from Dutch, English, Turkish |
| ⇧⌘S | Swap languages, using the translation as the new source |
| ⇧⌘C | Copy translation |
| ⌘K | Clear |
| ⌘↩ | Translate without waiting |

Apple's Writing Tools are turned off in this app, because they can send text to a server.

## Tests

```sh
swift test
```

Tests cover automatic translation after a typing pause, cancellation, manual translation without duplicate requests, automatic language changes and swaps, all six language directions, keeping the last translation visible without letting it be copied, naming the missing pack, text sizing, sentence matching, Turkish characters, request races, failed translations, removed/missing packs, empty input, clear, and multiline text. They use a controlled service because Apple's actual models depend on each Mac's installed language packs. A successful test run does not prove real engine availability or native keyboard behavior; those require testing the packaged app.

Apple references: [installed-language sessions](https://developer.apple.com/documentation/translation/translationsession/init(installedsource:target:)), [language availability](https://developer.apple.com/documentation/translation/languageavailability/status), [download languages on Mac](https://support.apple.com/guide/mac-help/translate-text-mchldd8b3c15/mac).

## Native UI check without language packs

```sh
Scripts/preview.sh                # builds and opens build/Translate UI Preview.app
```

This separate test-only app uses the production views and core with a controlled service. Its only translations are `Hallo.\nHoe gaat het?` ↔ `Hello.\nHow are you?` (with actual line breaks). It checks editing, undo, keyboard commands, clear, swap, and copy; it does not test Apple's engine. The fixture is excluded from `Translate.app`.

## License

[MIT](LICENSE)
