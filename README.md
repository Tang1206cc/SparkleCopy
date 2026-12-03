# SparkleCopy

[简体中文](README.zh-CN.md) · [Official website and download](https://sparkleai.top/en/products/sparklecopy/) · [Apache License 2.0](LICENSE)

SparkleCopy is a native clipboard manager for macOS 15 and later from **SparkleAI**. Find something you copied earlier, keep a favorite, or insert a saved reply without leaving your work for long. Your library stays on your Mac.

![SparkleCopy’s English library filtering clipboard history by type, with the selected text in the preview pane](docs/images/library-en.webp)

## From copy to paste

1. Open SparkleCopy and choose **Start recording**. A fresh library starts with recording paused. On macOS 15.4 or later, allow clipboard access for SparkleCopy in System Settings to capture continuously.
2. Copy text, a link, an image or a file in another app. Press **⇧⌘V** or open SparkleCopy from the menu bar. Search by content or source, or filter by type.
3. Copy the result, return to your destination and press **⌘V**. For formatted text, the context menu also offers plain text, removal of line breaks, and removal of spaces.

The [product page](https://sparkleai.top/en/products/sparklecopy/) links to the Mac App Store. The official binary is distributed outside mainland China. The version on the store can differ from the source here. The source version and build number live in [Info.plist](Resources/Info.plist).

## Working with a library

| When you want to… | Use |
| --- | --- |
| Recover an earlier copy | Search clipboard history with several keywords. Preview text and images before copying. Files are stored as references. |
| Reuse an answer or attachment | Create a snippet, edit its title, and organize snippets into groups. Favorites have their own groups and ordering. |
| Tidy a collection | Drag to reorder snippets or favorites. Shift-select a range to move or delete items together. Removing a group returns its items to the ungrouped list. |
| Bring up a smaller window | Choose a vertical or horizontal floating panel. Each remembers its position. Press Esc to dismiss it or enable closing after a copy. |
| Move a collection to another Mac | Export a JSON archive from Settings, then import it on the other Mac. Import merges entries and groups while preserving existing items and preferences. Re-select files when macOS needs fresh permission. |

![The vertical panel in light appearance and horizontal panel in dark appearance, both showing the same clipboard library](docs/images/panels-en.webp)

## Data and permissions

- **Local storage.** The app saves its library in its sandbox, under `Application Support/SparkleCopy/library.json`. Ordinary history defaults to 200 items and 30 days. Favorites and snippets are retained separately from those limits.
- **Sensitive content.** SparkleCopy skips items marked concealed, transient or automatically generated. Apps can copy sensitive text without a marker. Pause recording before copying material you want to keep out of history.
- **Files and exports.** The app uses security-scoped bookmarks for file references. A JSON export can contain readable text, file paths and embedded image data. It carries neither original files nor their access permissions. Store it where only its intended readers have access.
- **Shortcuts.** Standard key combinations work without Input Monitoring. The optional double-tap Command or Option shortcut uses that permission to recognize modifier taps while another app is active.
- **Networking.** Recording, search and copy work offline. The optional feedback form contacts SparkleAI when you start verification and sends your report, chosen attachments and optional environment details when you submit it. [Privacy and product terms](https://sparkleai.top/en/legal/sparklecopy/)

The interface follows the system appearance and supports 12 languages, including English, Simplified Chinese and Traditional Chinese.

## Architecture

| Component | Responsibility |
| --- | --- |
| [CopyCore](Sources/CopyCore) | Models clips, independent snippet and favorite groups, retention, search and archive merging. The store locks writes across processes, checks for stale snapshots and atomically replaces its JSON file. |
| [SparkleCopy](Sources/SparkleCopy) | SwiftUI renders the library and settings. AppKit owns the menu bar, floating windows and pasteboard. The app model coordinates capture with serial storage operations. |
| [Resources](Resources) | App identity and version, sandbox entitlements, privacy manifest and application icon. |
| [CopyCoreTests](Tests/CopyCoreTests) | Exercises persistence, legacy data, group operations, archive transfer, panel placement and failure paths. |

Swift Package Manager builds the executable and unit tests. The shared Xcode project packages the sandboxed app. Both use Apple SDKs and the system-provided libxml2 library. [Dependencies and artwork](docs/DEPENDENCIES.md)

## Build and run

On a Mac with full Xcode installed and selected, run the unit tests from the repository root. No external Swift package or signing identity is required for this step.

```sh
swift test
```

To build the signed universal app, use a valid **Apple Development** signing identity in your login keychain. The script selects it automatically when exactly one is available. Set `SPARKLECOPY_SIGN_IDENTITY` to your chosen identity if you have several. The development build has been tested with Xcode 27.1.

```sh
zsh scripts/build-app-store.sh
output/SparkleCopy.app/Contents/MacOS/SparkleCopy --self-test
open output/SparkleCopy.app
```

For a read-only tour with sample content, run `output/SparkleCopy.app/Contents/MacOS/SparkleCopy --preview` in place of the last command. See [Contributing](CONTRIBUTING.md) for the unsigned build and native regression checks.

## License and support

SparkleCopy’s original source, documentation and artwork in this repository are licensed under the [Apache License, Version 2.0](LICENSE). Attribution is in [NOTICE](NOTICE). The license’s trademark terms apply to the SparkleAI and SparkleCopy names and marks.

For a reproducible bug or feature suggestion, [open an issue](https://github.com/Tang1206cc/SparkleCopy/issues). For a security concern, follow the [private reporting instructions](SECURITY.md).
