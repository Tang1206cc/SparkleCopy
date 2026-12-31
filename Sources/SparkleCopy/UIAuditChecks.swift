import AppKit
import SwiftUI
#if SWIFT_PACKAGE
import CopyCore
#endif

/// Renders the actual views with synthetic data, without showing or activating windows.
/// Run the SwiftPM executable for exports; the sandboxed release cannot export to arbitrary folders.
enum UIAuditChecks {
    /// Export the real lifted capsule and insertion preview, using isolated data.
    @MainActor static func dragPreviews(output: URL) throws {
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        NSApplication.shared.setActivationPolicy(.accessory)
        for horizontal in [false, true] {
            let model = AppModel(testing: true)
            let deadline = Date().addingTimeInterval(10)
            while !model.ready && Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
            guard model.ready else { throw LibraryError.missing }
            var clips: [Clip] = []
            for index in 1...5 {
                var clip = Clip(kind: .text, title: "胶囊 \(index)", text: "拖动排序预览 \(index)", source: "排序验证", items: [[Representation("public.utf8-plain-text", Data("Preview \(index)".utf8))]])
                clip.isPhrase = true; clip.favorite = true; clips.append(clip)
            }
            model.state.clips = clips; model.state.phraseOrder = clips.map(\.id)
            model.state.preferences.recording = false; model.state.preferences.horizontal = horizontal
            model.mainPage = .phrases; model.quickPage = .phrases; Localization.language = "zh-Hans"
            let size = horizontal ? NSSize(width: 820, height: 294) : NSSize(width: 864, height: 576)
            let window = NSWindow(contentRect: NSRect(origin: NSPoint(x: -5000, y: -5000), size: size), styleMask: .borderless, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false; window.appearance = NSAppearance(named: .aqua)
            let host = NSHostingView(rootView: Group { if horizontal { QuickView(model: model, close: {}) } else { RootView(model: model) } })
            window.contentView = host; host.frame = NSRect(origin: .zero, size: size)
            host.layoutSubtreeIfNeeded(); host.displayIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.1))
            let coordinator = model.clipDragCoordinator
            let rows = coordinator.auditRows.filter { $0.window === window }.sorted { a,b in
                let x = a.convert(a.bounds, to: nil), y = b.convert(b.bounds, to: nil)
                return horizontal ? x.minX < y.minX : x.maxY > y.maxY
            }
            guard rows.count >= 3 else { throw LibraryError.missing }
            let source = rows[2], first = rows[0].convert(rows[0].bounds, to: nil), second = rows[1].convert(rows[1].bounds, to: nil)
            let start = CGPoint(x: 30, y: 22), origin = source.convert(start, to: nil)
            let destination = horizontal ? NSPoint(x: (first.maxX + second.minX) / 2, y: first.midY)
                : NSPoint(x: first.midX, y: (first.minY + second.maxY) / 2)
            coordinator.changed(id: source.id, owner: source.owner, start: start, translation: CGSize(width: destination.x - origin.x, height: origin.y - destination.y))
            guard let image = coordinator.auditPresentation.image, let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil), coordinator.auditPresentation.marker != nil else { throw LibraryError.missing }
            let tag = horizontal ? "horizontal" : "vertical"
            try NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:])!.write(to: output.appendingPathComponent("lifted-\(tag).png"))
            if let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
                host.cacheDisplay(in: host.bounds, to: bitmap)
                try bitmap.representation(using: .png, properties: [:])!.write(to: output.appendingPathComponent("insertion-\(tag).png"))
            }
            coordinator.cancel(); window.contentView = nil; window.close(); model.flush()
        }
        print("REAL VIEW DRAG PREVIEWS PASSED: 4 images")
    }
    @MainActor static func run(output: URL) throws {
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        var files: [String] = []
        func snapshot<V: View>(_ view: V, size: NSSize, appearance: NSAppearance, name: String,
                               checkMinimumWidth: Bool = false) throws {
            try autoreleasepool {
                let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: .borderless, backing: .buffered, defer: false)
                window.isReleasedWhenClosed = false; window.appearance = appearance
                let host = NSHostingView(rootView: view); window.contentView = host
                host.frame = NSRect(origin: .zero, size: size)
                host.layoutSubtreeIfNeeded(); host.displayIfNeeded()
                if checkMinimumWidth {
                    // fittingSize gives the ideal size, not the response to a narrow proposal.
                    let width = NSHostingController(rootView: view).sizeThatFits(in: size).width
                    guard width <= size.width else {
                        throw NSError(domain: "OversizedLayout", code: 1, userInfo: [
                            NSLocalizedDescriptionKey: "\(name) needs \(width) pt at \(size.width) pt"
                        ])
                    }
                }
                guard let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else {
                    throw NSError(domain: "SparkleCopyLayout", code: 1)
                }
                host.cacheDisplay(in: host.bounds, to: bitmap)
                guard bitmap.pixelsWide > 0, bitmap.pixelsHigh > 0,
                      let first = bitmap.colorAt(x: 0, y: 0),
                      stride(from: 0, to: bitmap.pixelsWide, by: 7).contains(where: {
                          bitmap.colorAt(x: $0, y: bitmap.pixelsHigh / 2) != first
                      }) else { throw NSError(domain: "EmptyLayout", code: 1, userInfo: [NSLocalizedDescriptionKey: name]) }
                guard let png = bitmap.representation(using: .png, properties: [:]) else {
                    throw NSError(domain: "SparkleCopyLayout", code: 2)
                }
                try png.write(to: output.appendingPathComponent(name), options: .atomic)
                files.append(name); window.contentView = nil; window.close()
            }
        }
        let requested = ProcessInfo.processInfo.environment["SPARKLECOPY_AUDIT_LANGUAGES"]?.split(separator: ",").map(String.init)
        let languages = requested ?? Localization.languageChoices.map(\.code)
        guard !languages.isEmpty, Set(languages).count == languages.count,
              Set(languages).isSubset(of: Set(Localization.supportedLanguages)) else { throw LibraryError.missing }
        for language in languages {
            for dark in [false, true] {
                let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)!
                app.appearance = appearance
                for size in [NSSize(width: 864, height: 576), NSSize(width: 800, height: 488)] {
                    for page in Page.allCases {
                        let model = AppModel(preview: true)
                        model.state.preferences.language = language; model.state.preferences.shortcut = "doubleCommand"
                        model.mainPage = page; Localization.language = language
                        if language == "en" && page == .history {
                            for index in model.state.clips.indices {
                                model.state.clips[index].source = "Preview"
                                if model.state.clips[index].kind == .text {
                                    let title = model.state.clips[index].favorite ? "Project notes" : "Ideas for the next release"
                                    model.state.clips[index].title = title
                                    model.state.clips[index].text = title
                                }
                            }
                        }
                        try snapshot(RootView(model: model), size: size, appearance: appearance,
                                     name: "main-\(language)-\(dark ? "dark" : "light")-\(Int(size.width))-\(page.symbol).png")
                    }
                }
                // Expanded height exposes all existing settings rows and language options.
                // Width stays at the minimum supported main-window width.
                let localized = AppModel(preview: true)
                localized.state.preferences.language = language; localized.state.preferences.shortcut = "doubleCommand"
                localized.modifierAccess = false; localized.clipboardAccess = .denied
                localized.mainPage = .settings; Localization.language = language
                try snapshot(LegalView(model: localized), size: NSSize(width: 510, height: 320), appearance: appearance,
                             name: "legal-\(language)-\(dark ? "dark" : "light").png")
                try snapshot(RootView(model: localized), size: NSSize(width: 800, height: 1100), appearance: appearance,
                             name: "settings-full-\(language)-\(dark ? "dark" : "light").png")
                localized.mainPage = .language
                try snapshot(RootView(model: localized), size: NSSize(width: 800, height: 1000), appearance: appearance,
                             name: "languages-full-\(language)-\(dark ? "dark" : "light").png")
                try snapshot(GroupManager(model: localized, scope: .phrases), size: NSSize(width: 520, height: 610), appearance: appearance,
                             name: "groups-\(language)-\(dark ? "dark" : "light").png")
                for scope in [GroupScope.phrases, .favorites] {
                    let fixture = AppModel(preview: true)
                    fixture.state.preferences.language = language; Localization.language = language
                    fixture.state.phraseGroups = ["工作", "常用回复", "学习", "空分组", "长分组名称，用于检查多行显示", "生活", "旅行", "项目"]
                    fixture.state.favoriteGroups = fixture.state.phraseGroups
                    for (index, text) in ["会议改到明天下午三点", "谢谢，我已经收到", "这是一个示例条目", "请查收附件"].enumerated() {
                        var clip = Clip(kind: .text, title: text, text: text, source: "QA", items: [[Representation("public.utf8-plain-text", Data(text.utf8))]])
                        clip.isPhrase = true; clip.favorite = true; clip.group = index < 2 ? "工作" : "学习"; clip.favoriteGroup = clip.group
                        fixture.state.clips.append(clip)
                    }
                    try snapshot(GroupManager(model: fixture, scope: scope), size: NSSize(width: 520, height: 610), appearance: appearance,
                                 name: "management-\(scope.rawValue)-\(language)-\(dark ? "dark" : "light").png")
                    // The sidebar consumes part of the window. Include it and the longer
                    // deselect-all label when checking the minimum supported width.
                    fixture.mainPage = scope == .phrases ? .phrases : .favorites
                    let ids = fixture.state.orderedClips(scope).map(\.id)
                    try snapshot(RootView(model: fixture, initialSelection: Set(ids)),
                                 size: NSSize(width: 800, height: 520), appearance: appearance,
                                 name: "batch-\(scope.rawValue)-main-\(language)-\(dark ? "dark" : "light").png",
                                 checkMinimumWidth: true)
                    for layout in ["vertical", "horizontal"] {
                        fixture.state.preferences.horizontal = layout == "horizontal"
                        let size = layout == "vertical" ? NSSize(width: 620, height: 374) : NSSize(width: 820, height: 238)
                        try snapshot(LibraryView(model: fixture, page: fixture.mainPage, compact: true, selecting: true, selection: Set(ids.prefix(2))),
                                     size: size, appearance: appearance, name: "batch-\(scope.rawValue)-\(layout)-\(language)-\(dark ? "dark" : "light").png")
                    }
                }
                try snapshot(PhraseEditor(model: localized, clip: nil), size: NSSize(width: 480, height: 420), appearance: appearance,
                             name: "editor-\(language)-\(dark ? "dark" : "light").png")
                try snapshot(StatusMenuView(model: localized, open: { _ in }, openMain: {}, quit: {}), size: NSSize(width: 232, height: 202), appearance: appearance,
                             name: "status-\(language)-\(dark ? "dark" : "light").png")
                for horizontal in [false, true] {
                    for page in [Page.history, .phrases, .favorites] {
                        let model = AppModel(preview: true)
                        model.state.preferences.language = language; model.state.preferences.horizontal = horizontal
                        model.quickPage = page; Localization.language = language
                        try snapshot(QuickView(model: model, close: {}),
                                     size: horizontal ? NSSize(width: 820, height: 294) : NSSize(width: 620, height: 430),
                                     appearance: appearance,
                                     name: "quick-\(language)-\(dark ? "dark" : "light")-\(horizontal ? "horizontal" : "vertical")-\(page.symbol).png")
                    }
                }
            }
        }
        guard Set(files).count == languages.count * 68 else { throw LibraryError.missing }
        for name in files where name.contains("-dark-") {
            let light = name.replacingOccurrences(of: "-dark-", with: "-light-")
            guard try Data(contentsOf: output.appendingPathComponent(name)) != Data(contentsOf: output.appendingPathComponent(light))
            else { throw NSError(domain: "IdenticalLayoutPair", code: 1, userInfo: [NSLocalizedDescriptionKey: name]) }
        }
        let report: [String: Any] = ["render_count": files.count, "files": files, "synthetic_data_only": true,
                                     "windows_shown": false, "languages": languages]
        try JSONSerialization.data(withJSONObject: report, options: [.sortedKeys, .prettyPrinted]).write(to: output.appendingPathComponent("layout-report.json"))
        print("NATIVE LAYOUT RENDERS PASSED: \(files.count)")
    }
}
