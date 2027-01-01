# Contributing to SparkleCopy

Issues and pull requests are welcome in English or Chinese. 欢迎使用中文提交问题和改进。

For a bug, include the macOS version, chip, SparkleCopy version/build, the affected surface (main window, menu bar or quick panel), and steps using sample clipboard content. For permission problems, include whether recording was enabled and which shortcut was selected. Use fictional text and files in screenshots and archive examples. [Report sensitive issues privately](SECURITY.md).

## Set up a change

Use full Xcode on macOS. Run `swift test` from the root. If you add a Swift file or a bundled resource, check the inputs to `scripts/generate-xcode-project.py`, regenerate the project, and include the resulting Xcode changes in your pull request.

To check that the app compiles without a developer certificate:

```sh
bash scripts/prepare-framework.sh
xcodebuild -project SparkleCopy.xcodeproj -scheme SparkleCopy \
  -configuration Release -destination 'generic/platform=macOS' \
  -derivedDataPath output/Build CODE_SIGNING_ALLOWED=NO build
```

For isolated regressions, run the following in a macOS desktop session after building the Swift package.

```sh
swift build
SPARKLECOPY_AUDIT_LANGUAGES=zh-Hans,en,nl bash scripts/check-native.sh .build/debug/SparkleCopy output/Checks
```

Omit the language override for all 12 languages. Set `SPARKLECOPY_STRESS=1` to include the larger image, long text and five-second lock scenarios. Use a fresh output directory when comparing runs. Inspect the rendered views as well as the automated checks. CI runs the full matrix weekly and on manual dispatch.

After publication, run `bash scripts/check-release.sh "v$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Resources/Info.plist)"` from the matching checkout. The release job downloads the public artifacts, checks their digests, Sparkle signatures, app identity, update settings, ZIP app permissions, architectures, entitlements, code signatures and notarization tickets, then removes its temporary copy. It needs no signing credentials. Verify an actual upgrade in a separate account when a newer version is available.

For runtime checks, build the signed app as described in the [README](README.md). These entry points exercise the native app with sample data:

```sh
output/dev/SparkleCopy.app/Contents/MacOS/SparkleCopy --self-test
output/dev/SparkleCopy.app/Contents/MacOS/SparkleCopy --audit-checks
output/dev/SparkleCopy.app/Contents/MacOS/SparkleCopy --preview
```

The self-test uses a named pasteboard. The audit exercises storage, clipboard representation and window behavior with temporary data. Preview opens the real interface with an in-memory library. Close the preview normally when finished.

## Send a pull request

Describe the user-visible change, how to reproduce it and the checks you ran. For interface changes, show the affected light or dark appearance using sample content. For changes to persistence or imports, cover existing archives and the failure path as well as a successful write.

Keep changes focused. Version and build numbers are maintained in `Resources/Info.plist`. Contributions are accepted under the [Apache License 2.0](LICENSE).
