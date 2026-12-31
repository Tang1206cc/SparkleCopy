# SparkleCopy

[简体中文](README.zh-CN.md) · [Download the latest version](https://github.com/Tang1206cc/SparkleCopy/releases/latest) · [Apache License 2.0](LICENSE)

SparkleCopy is a native clipboard manager for macOS 15 and later from **SparkleAI**. Find something you copied earlier, keep a favorite, or insert a saved reply without leaving your work for long. Your library stays on your Mac.

![Clipboard history with the new sidebar, type filters and a preview of meeting notes](docs/images/library-en.webp)

## From copy to paste

1. Open SparkleCopy and choose **Start recording**. A fresh library starts with recording paused. On macOS 15.4 or later, allow clipboard access for SparkleCopy in System Settings to capture continuously.
2. Copy text, a link, an image or a file in another app. Press **⇧⌘V** or open SparkleCopy from the menu bar. Search by content or source, or filter by type.
3. Copy the result, return to your destination and press **⌘V**. For formatted text, the context menu also offers plain text, removal of line breaks, and removal of spaces.

**Install** the universal DMG from [GitHub Releases](https://github.com/Tang1206cc/SparkleCopy/releases/latest). Drag SparkleCopy to Applications. Official releases are Developer ID signed and notarized by Apple for Apple silicon and Intel. Moving from the Mac App Store? Read the [migration guide](docs/MIGRATION.md) first.

## Working with a library

| When you want to… | Use |
| --- | --- |
| Recover an earlier copy | Search clipboard history with several keywords. Preview text and images before copying. Files are stored as references. |
| Reuse an answer or attachment | Create a snippet, edit its title, and organize snippets into groups. Favorites have their own groups and ordering. |
| Tidy a collection | Drag to reorder snippets or favorites. Shift-select a range to move or delete items together. Removing a group returns its items to the ungrouped list. |
| Bring up a smaller window | Choose a vertical or horizontal floating panel. Each remembers its position. Press Esc to dismiss it or enable closing after a copy. |
| Move a collection to another Mac | Export a JSON archive from Settings, then import it on the other Mac. Import merges entries and groups while preserving existing items and preferences. Re-select files when macOS needs fresh permission. |

Use ↑ and ↓ to select items in either panel. When the horizontal cards have focus, ← and → also work. Press Return to copy the selected item.

![The vertical panel showing clipboard history in light mode and the horizontal panel showing snippets in dark mode](docs/images/panels-en.webp)

## Data and permissions

**Recording in 1.4.0.** When you start or resume recording, SparkleCopy waits for the next copy. If you still use 1.3.0, replace sensitive clipboard contents with harmless text before resuming. Capture is periodic, so rapid changes may leave only the latest copy. If a write fails, check the recording status.

**Importing a library.** Review new items, duplicates, conflicts and estimated cleanup before importing. For conflicts, keep the local version by default or save both. Mark restored items as favorites before copying new content if you want to keep them. Copying an item from SparkleCopy does not extend its retention period.

- **Local storage.** The app saves its library in its sandbox, under `Application Support/SparkleCopy/library.json`. Ordinary history defaults to 200 items and 30 days. Favorites and snippets are retained separately from those limits.
- **Sensitive content.** SparkleCopy skips items marked concealed, transient or automatically generated. Apps can copy sensitive text without a marker. Pause recording before copying material you want to keep out of history.
- **Files and exports.** The app uses security-scoped bookmarks for file references. A JSON export can contain readable text, file paths and embedded image data. It carries neither original files nor their access permissions. Store it where only its intended readers have access.
- **Shortcuts.** Standard key combinations work without Input Monitoring. The optional double-tap Command or Option shortcut uses that permission to recognize modifier taps while another app is active.
- **Network and updates.** Capture, search and copy work offline. By default Sparkle checks GitHub on launch. Turn this off or check manually in Updates. You decide when to download and install. No clipboard or library contents are sent. Read the privacy policy, terms and licenses offline from the main window footer.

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

Select a full Xcode installation. SwiftPM downloads the pinned Sparkle dependency on first use. Tests need no certificate. A development app requires an Apple Development signing identity. If several are available, set SPARKLECOPY_SIGN_IDENTITY to the certificate SHA-1.

```sh
swift test
python3 -B scripts/build.py output/dev
output/dev/SparkleCopy.app/Contents/MacOS/SparkleCopy --self-test
open output/dev/SparkleCopy.app --args --preview
```

Choose a new output directory. Development and preview builds leave the production updater off. See [Contributing](CONTRIBUTING.md) and [Releasing](docs/RELEASING.md).

## License and support

SparkleCopy’s original source, documentation and artwork in this repository are licensed under the [Apache License, Version 2.0](LICENSE). Attribution is in [NOTICE](NOTICE). The license’s trademark terms apply to the SparkleAI and SparkleCopy names and marks.

For a reproducible bug or feature suggestion, [open an issue](https://github.com/Tang1206cc/SparkleCopy/issues). For a security concern, follow the [private reporting instructions](SECURITY.md).
