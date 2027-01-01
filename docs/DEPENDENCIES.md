# Dependencies and artwork

| Material | Source and use | Distribution |
| --- | --- | --- |
| SparkleCopy, CopyCore and their tests | Swift sources in this repository | Apache-2.0 applies to the project's original work. |
| Apple frameworks, Swift libraries and system symbols | SwiftUI, AppKit, Carbon, Service Management and other SDK modules provide the native UI, pasteboard, shortcuts and system integration. Symbols, system fonts and the Glass sound are requested by name at runtime. | The build uses the installed Apple SDK. The repository contains no SDK, font files, sound recordings or SF Symbols asset pack. |
| libxml2 | The HTML-to-text reader in `AppModel.swift` calls the macOS system library through its SDK module. | The repository contains no libxml2 source, headers or library binary. Upstream publishes its [copyright and permission notices](https://github.com/GNOME/libxml2/blob/master/Copyright). |
| Application icon | SparkleCopy’s clipboard-and-star artwork. The README icon is the 256 px PNG from AppIcon.icns. [The drawing script](../scripts/make-icon.swift) produces the iconset used to build AppIcon.icns. | Project artwork. |
| [Sparkle 2.11.2](https://github.com/sparkle-project/Sparkle/releases/tag/2.11.2) | Sandboxed update checks, signature verification and installation. | [Upstream license and bundled notices](../Sources/SparkleCopy/DistributionResources/Sparkle-LICENSE) are included with the app. |
| README illustrations | Localized product views composed from SparkleCopy’s own interface using synthetic library entries and the app icon. | English and Chinese images are checked into the repository for offline viewing. |

[Package.swift](../Package.swift) declares the app, its local core target and the tests. SwiftPM pins Sparkle. The Xcode build uses the same upstream archive, checks the SHA-256 before extraction and embeds Sparkle.framework. The update panel adapts [SparkleScroll](https://github.com/Tang1206cc/SparkleScroll) by Sparkle under Apache-2.0. List the actual linked libraries of a local build with:

```sh
otool -L output/dev/SparkleCopy.app/Contents/MacOS/SparkleCopy
```

The root [LICENSE](../LICENSE) and [NOTICE](../NOTICE) are included in the app bundle’s resources. Copyright and trademark rights in third-party system components remain with their owners.
