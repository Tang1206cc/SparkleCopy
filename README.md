<p align="center">
  <img src="docs/images/app-icon.png" width="88" height="88" alt="">
</p>
<h1 align="center">SparkleCopy</h1>
<p align="center">
  A native clipboard manager for Mac by <strong>SparkleAI</strong>.<br>
  Search your history and reuse snippets without leaving the keyboard.
</p>
<p align="center">
  <strong><a href="https://github.com/Tang1206cc/SparkleCopy/releases/latest">Download for macOS</a></strong> ·
  <a href="README.zh-CN.md">简体中文</a> ·
  <a href="https://github.com/Tang1206cc/SparkleCopy/issues">Issues</a>
</p>

![Clipboard history filtered by type, with a preview of meeting notes on the right](docs/images/library-en.webp)

## Install or update

**macOS 15 or later · Apple silicon and Intel**

Official builds are signed with Developer ID and notarized by Apple.

- **First install** — Open the [latest release](https://github.com/Tang1206cc/SparkleCopy/releases/latest), download the **DMG** and drag SparkleCopy into Applications. Eject the disk image and open the installed app. The ZIP is for the updater.
- **Already using the GitHub version?** Choose **Updates → Check for Updates**. You decide when to download and install.
- **Moving from the Mac App Store?** Follow the [migration guide](docs/MIGRATION.md) before replacing your copy.

## Find your first copy

1. Click **Start recording**. A new library starts paused. Copy some text in another app. On macOS 15.4 or later, allow clipboard access in System Settings for continuous recording.
2. Press **⇧⌘V** or use the menu bar to open the quick panel. Search by content, source app or group. Combine keywords or filter by type.
3. Select a result and press **Return** to copy it. Switch to your destination and press **⌘V** to paste. For text, the context menu also offers plain text, removing line breaks and removing spaces.

Use **↑ ↓** in either panel. In the horizontal panel, **← →** also work when the cards have focus. **Esc** closes the panel. Each layout remembers its position.

![Vertical history panel in light mode and horizontal snippets panel in dark mode](docs/images/panels-en.webp)

## Keep the things you reuse

- **Favorites** keep important items beyond the usual history limits. By default, ordinary history holds up to 200 items for up to 30 days. Copying an entry again from SparkleCopy does not extend its lifetime.
- **Snippets** keep replies, links and file references under titles you choose. Snippets and favorites each have their own groups and custom order.
- **Organize in batches** by holding Shift to select a range, then moving or deleting the selection. Drag to reorder snippets or favorites. Removing a group leaves its items ungrouped.

The app follows the system appearance and supports 12 languages, including English, Simplified Chinese and Traditional Chinese.

## Privacy and data

Recording, search and copying work offline. Your library stays in the app’s sandbox on your Mac. Launch checks contact GitHub through Sparkle and send no clipboard or library contents. Turn them off in **Updates**. The main window footer opens the privacy policy, terms and licenses offline.

<details>
<summary><strong>Recording and sensitive content</strong></summary>

Since 1.4.0, starting or resuming recording waits for the next copy. On 1.3.0, replace sensitive clipboard contents with harmless text before resuming. SparkleCopy skips items marked concealed, transient or automatically generated. Some apps leave sensitive text unmarked, so pause recording before copying anything you want to keep out of history.

Recording checks the clipboard periodically. Rapid changes can leave only the latest copy. If a write fails, check the recording status.

</details>

<details>
<summary><strong>Keyboard shortcuts and Input Monitoring</strong></summary>

The default **⇧⌘V** works without Input Monitoring. Double-tapping Command or Option while using another app requires Input Monitoring. If it works only inside SparkleCopy, check this permission in System Settings and confirm you opened the copy in Applications.

</details>

<details>
<summary><strong>Exporting or moving a library</strong></summary>

Export JSON in Settings and keep it private. It can contain readable text, images and file paths. Files are references. The export excludes the files themselves, macOS access permissions and preferences. You may need to select the original files again on the other Mac.

Import previews additions, duplicates, conflicts and estimated cleanup. Keep the local version of a conflict by default or save both. Favorite older items you want to keep before recording new content, when retention limits apply.

</details>

## Build from source

With full Xcode selected, run `swift test`. SwiftPM fetches the pinned Sparkle dependency. Tests need no signing certificate. For an unsigned build and native regression checks, see [Contributing](CONTRIBUTING.md).

<details>
<summary><strong>Signed development build and project layout</strong></summary>

Use a fresh output directory and an Apple Development identity. If several are available, set `SPARKLECOPY_SIGN_IDENTITY` to the certificate’s SHA-1.

```sh
python3 -B scripts/build.py output/dev
output/dev/SparkleCopy.app/Contents/MacOS/SparkleCopy --self-test
open -n output/dev/SparkleCopy.app --args --preview
```

Preview uses an in-memory library. Development and preview builds leave production updates off.

- [CopyCore](Sources/CopyCore) handles search, retention, archive merging and atomic storage with cross-process locking. See [core tests](Tests/CopyCoreTests).
- [SparkleCopy](Sources/SparkleCopy) combines SwiftUI views with AppKit windows, the menu bar and pasteboard. [Resources](Resources) contains app metadata, entitlements, the privacy manifest and icon.
- [Dependencies and artwork](docs/DEPENDENCIES.md) · [Release process](docs/RELEASING.md)

</details>

## Support and license

Use **fictional examples** in [public issues](https://github.com/Tang1206cc/SparkleCopy/issues/new/choose). [Report security or privacy concerns privately](SECURITY.md).

Original code, documentation and artwork are available under the [Apache License 2.0](LICENSE). See [NOTICE](NOTICE) for attribution. The license’s trademark terms apply to the SparkleAI and SparkleCopy names and marks.
