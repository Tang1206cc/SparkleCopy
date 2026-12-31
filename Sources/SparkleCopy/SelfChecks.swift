import AppKit
#if SWIFT_PACKAGE
import CopyCore
#endif

enum SelfChecks {
    @MainActor static func run() throws {
        var count = 0
        func check(_ condition: Bool, _ label: String) throws {
            if !condition { throw NSError(domain: "SparkleCopySelfCheck", code: 1, userInfo: [NSLocalizedDescriptionKey: label]) }
            count += 1
        }
        for language in Localization.supportedLanguages where language != "zh-Hans" {
            let labels = Localization.libraryLabels[language] ?? [:]
            try check(Set(labels.keys) == Set(Localization.libraryKeys) && labels.values.allSatisfy { !$0.isEmpty },
                      "Recording and transfer strings complete for \(language)")
        }
        try check(NSSound(named: NSSound.Name("Glass")) != nil, "Recording notification system sound available")
        let plain = NSPasteboardItem(); plain.setString("你好 SparkleCopy", forType: .string)
        let text = try AppModel.capture([plain], source: "SelfCheck")!
        try check(text.kind == .text && text.text == "你好 SparkleCopy", "Text capture")
        let link = NSPasteboardItem(); link.setString("https://github.com/Tang1206cc/SparkleCopy", forType: .string)
        try check(try AppModel.capture([link], source: "SelfCheck")?.kind == .link, "Link classification")
        var linkPhrase = try AppModel.capture([link], source: "SelfCheck")!
        linkPhrase.isPhrase = true
        try check(linkCardHeading(linkPhrase, address: linkPhrase.text) == "github.com", "URL title falls back to the host")
        linkPhrase.title = "团队工作台"
        try check(linkCardHeading(linkPhrase, address: linkPhrase.text) == linkPhrase.title, "Named link phrase keeps its title")
        var card = text
        card.text = "\n\r\n第一行\r\n\n第二行\u{2028}第三行"
        try check(textCardLines(card) == ("第一行", "第二行"), "Text card skips empty lines and respects CRLF")
        card.isPhrase = true
        card.title = "第一行"
        try check(textCardLines(card) == ("第一行", "第二行"), "Phrase card avoids repeating the title")
        card.title = "工作"
        try check(textCardLines(card) == ("工作", "第一行"), "Named phrase card shows the first line")
        card.text = "工作"
        try check(textCardLines(card) == ("工作", nil), "Single-line phrase needs no subtitle")
        card.text = "\n\n"
        try check(textCardLines(card) == ("工作", nil), "Blank lines keep the phrase title")
        for (input, expected) in [
            ("https://example.com/notes followed by an annotation", ClipKind.text),
            ("https://example.com/one https://example.org/two", .text),
            ("  https://example.com/notes%20with%20spaces  \n", .link),
            ("https://例子.测试/章节", .link)
        ] {
            let item = NSPasteboardItem()
            item.setString(input, forType: .string)
            let captured = try AppModel.capture([item], source: "SelfCheck")
            try check(captured?.kind == expected && captured?.text == input, "Classify a single URL without changing the clipboard text: \(input)")
        }
        let mixed = NSPasteboardItem(); mixed.setString("https://example.com\nmore text", forType: .string)
        try check(try AppModel.capture([mixed], source: "SelfCheck")?.kind == .text, "Multiline is text")
        let native = NSAttributedString(string: "Rich text 你好")
        let rich = NSPasteboardItem()
        rich.setData(try native.data(from: NSRange(location: 0, length: native.length), documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf]), forType: .rtf)
        let richCapture = try AppModel.capture([rich], source: "SelfCheck")!
        try check(richCapture.text == native.string && richCapture.items[0][0].type == NSPasteboard.PasteboardType.rtf.rawValue, "Rich text retention")
        rich.setString("", forType: .string)
        try check(try AppModel.capture([rich], source: "SelfCheck")?.text == native.string, "Empty plain representation falls back to rich text")
        try check(try AppModel.capture([plain, rich], source: "SelfCheck")?.text == text.text + "\n" + native.string,
                  "Mixed items keep the rich-text tail when its plain representation is empty")
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 2, pixelsHigh: 2, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        let image = NSPasteboardItem(); image.setData(bitmap.representation(using: .png, properties: [:])!, forType: .png)
        try check(try AppModel.capture([image], source: "SelfCheck")?.kind == .image, "Image capture")
        let dual = NSPasteboardItem()
        dual.setData(bitmap.representation(using: .png, properties: [:])!, forType: .png)
        dual.setData(Data(repeating: 0, count: LibraryStore.itemLimit + 1), forType: .tiff)
        let dualCapture = try AppModel.capture([dual], source: "SelfCheck")!
        try check(dualCapture.items[0].count == 1 && dualCapture.items[0][0].type == NSPasteboard.PasteboardType.png.rawValue, "PNG preferred over duplicate TIFF")
        let tiffOnly = NSPasteboardItem(); tiffOnly.setData(bitmap.tiffRepresentation!, forType: .tiff)
        let tiffCapture = try AppModel.capture([tiffOnly], source: "SelfCheck")!
        try check(tiffCapture.items[0][0].type == NSPasteboard.PasteboardType.png.rawValue, "TIFF normalized to lossless PNG")
        let file = NSPasteboardItem(); file.setString(URL(fileURLWithPath: "/tmp/SparkleCopy-test-only.txt").absoluteString, forType: .fileURL)
        let file2 = NSPasteboardItem(); file2.setString(URL(fileURLWithPath: "/tmp/SparkleCopy-test-only-2.txt").absoluteString, forType: .fileURL)
        let files = try AppModel.capture([file, file2], source: "SelfCheck")!
        try check(files.kind == .file && files.items.count == 2, "Multi-file boundaries")
        let empty = NSPasteboardItem(); empty.setString("ignored", forType: .init("com.sparklecopy.unsupported"))
        try check(try AppModel.capture([empty], source: "SelfCheck") == nil, "Unsupported formats")
        // Named pasteboard only: the user's general clipboard is never touched.
        let pb = NSPasteboard(name: .init("com.sparklecopy.selfcheck.\(UUID())"))
        defer { pb.releaseGlobally() }
        let output = text.items.map { values in let item = NSPasteboardItem(); for value in values { item.setData(value.data, forType: .init(value.type)) }; return item }
        try check(pb.writeObjects(output), "Native pasteboard write")
        try check(pb.string(forType: .string) == text.text, "Native pasteboard round trip")
        let writer = AppModel(testing: true)
        let modeItem = NSPasteboardItem(); modeItem.setString("SparkleCopyQA-19 A B\nC\tD", forType: .string)
        modeItem.setData(try native.data(from: NSRange(location: 0, length: native.length), documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf]), forType: .rtf)
        let modeClip = try AppModel.capture([modeItem], source: "SelfCheck")!
        for mode in [CopyMode.plainText, .withoutNewlines, .withoutSpaces] {
            writer.copy(modeClip, mode: mode, pasteboard: pb)
            try check(pb.string(forType: .string) == mode.transform(modeClip.text), "Native text transform \(mode)")
            try check(pb.data(forType: .rtf) == nil, "Rich attributes removed \(mode)")
        }
        writer.copy(modeClip, pasteboard: pb)
        try check(pb.data(forType: .rtf) != nil, "Original copy keeps rich attributes")
        let fileURL = FileManager.default.temporaryDirectory.appendingPathComponent("SparkleCopyQA-19-\(UUID()).txt")
        try Data("SparkleCopyQA-19 file payload".utf8).write(to: fileURL)
        let fileItem = NSPasteboardItem(); fileItem.setString(fileURL.absoluteString, forType: .fileURL)
        let fileClip = try AppModel.capture([fileItem], source: "SelfCheck")!
        writer.copy(fileClip, pasteboard: pb)
        let readURLs = pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        try check(readURLs.count == 1 && readURLs.first?.standardizedFileURL == fileURL.standardizedFileURL, "Native URL copy transfers file reference")
        let mixedFile = try AppModel.capture([fileItem, plain], source: "SelfCheck")!
        writer.copy(mixedFile, pasteboard: pb)
        let mixedItems = pb.pasteboardItems ?? []
        try check(mixedItems.count == 2 && mixedItems[0].string(forType: .fileURL) != nil && mixedItems[1].string(forType: .string) == text.text,
                  "Original copy preserves a separate text item alongside a native file reference")
        writer.flush()
        for language in Localization.supportedLanguages {
            try check(Distribution.isComplete(language), "Offline policy and updates in \(language)")
        }
        Localization.language = "en"; try check(L("快捷用语") == "Snippets", "English translation")
        Localization.language = "zh-Hant"; try check(L("快捷用语") == "快捷用語", "Traditional Chinese translation")
        for (preferences, expected) in [(["zh-CN"], "zh-Hans"), (["zh-TW"], "zh-Hant"), (["zh-HK"], "zh-Hant"), (["en-US"], "en"), (["fr-FR"], "fr"), (["fr-FR", "zh-TW"], "fr"), (["ja-JP"], "ja"), (["de-DE"], "de"), (["es-MX"], "es"), (["ko-KR"], "ko"), (["pt-BR"], "pt-BR"), (["pt"], "pt-BR"), (["it-IT"], "it"), (["nl-NL"], "nl"), (["ru-RU"], "ru"), (["ar", "de-DE"], "de"), (["ar"], "en")] {
            try check(Localization.resolveSystemLanguage(preferences) == expected, "System language resolution")
        }
        let sourceKeys = Set(Localization.english.keys)
        for (code, dictionary) in Localization.translations {
            try check(Set(dictionary.keys) == sourceKeys, "Complete translation keys: \(code)")
            try check(dictionary.values.allSatisfy { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }, "Nonempty translations: \(code)")
            try check(NSAttributedString(string: dictionary["拷贝之间，自有从容"]!, attributes: [.font: NSFont.systemFont(ofSize: 10)]).size().width <= 128, "Compact menu slogan fits: \(code)")
            Localization.language = code
            try check(L("快捷用语") == dictionary["快捷用语"], "Explicit language lookup: \(code)")
            let originalSystem = Localization.systemLanguage
            Localization.systemLanguage = code; Localization.language = "system"
            try check(L("快捷用语") == dictionary["快捷用语"], "System lookup: \(code)")
            try check(RelativeClipTime.label(date: Date(), now: Date(), language: code) == dictionary["刚刚"], "Recent date lookup: \(code)")
            Localization.systemLanguage = originalSystem
        }
        try check(Set(Localization.languageChoices.map(\.code)) == Set(Localization.translations.keys).union(["en", "zh-Hans", "zh-Hant"]), "Language choices match dictionaries")
        for (count, expected) in [(1, "1 запись"), (2, "2 записи"), (5, "5 записей"), (11, "11 записей"), (21, "21 запись"), (22, "22 записи"), (114, "114 записей")] {
            try check(Localization.itemCount(count, language: "ru") == expected, "Russian item count: \(count)")
        }
        try check(Localization.itemCount(1, language: "zh-Hans") == "1 条内容", "Existing Chinese counts unchanged")
        try check(Localization.itemCount(1, language: "en") == "1 item", "English singular item count")
        func awaitState(_ predicate: () -> Bool) throws {
            let deadline = Date().addingTimeInterval(5)
            while !predicate() && Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
            try check(predicate(), "Isolated language preference save completed")
        }
        let preferenceURL = FileManager.default.temporaryDirectory.appendingPathComponent("SparkleCopy-language-\(UUID())/library.json")
        let preferenceModel = AppModel(testing: true, testLibraryURL: preferenceURL)
        try awaitState { preferenceModel.ready }
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        let baseline = preferenceModel.state
        for code in Localization.languageChoices.map(\.code) + ["system"] {
            preferenceModel.preference { $0.language = code }
            try awaitState { preferenceModel.state.preferences.language == code }
            preferenceModel.flush()
            let stored = try LibraryStore(url: preferenceURL).snapshot
            var expected = baseline; expected.preferences.language = code
            try check(try encoder.encode(stored) == encoder.encode(expected), "Language save preserves all other data: \(code)")
        }
        Localization.language = "system"
        try check(writer.displayLanguage == Localization.systemLanguage, "Default follows system for text and dates")
        try check(Localization.effectiveLanguage("zh-Hant") == "zh-Hant", "Explicit language overrides system")
        Localization.language = "zh-Hans"
        print("NATIVE SELF CHECKS PASSED: \(count)")
    }
}
