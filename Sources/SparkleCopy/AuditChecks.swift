import AppKit
import SwiftUI
import Combine
#if SWIFT_PACKAGE
import CopyCore
#endif

/// End-to-end model checks use an isolated library and named pasteboard only.
enum AuditChecks {
    @MainActor static func run() throws {
        try groupManagementChecks()
        try historyRefreshChecks()
        try fileRelocationChecks()
        try boundaryChecks()
        try responsivenessChecks()
        try selectionCopyChecks()
        var checks = 0
        func check(_ value: Bool, _ label: String) throws {
            guard value else { throw NSError(domain: "SparkleCopyAudit", code: 1, userInfo: [NSLocalizedDescriptionKey: label]) }
            checks += 1
        }
        func wait(_ condition: () -> Bool) throws {
            let deadline = Date().addingTimeInterval(8)
            while !condition(), Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.005)) }
            try check(condition(), "Asynchronous storage completed")
        }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("SparkleCopy-Audit-\(UUID())")
        let libraryURL = folder.appendingPathComponent("library.json")
        let model = AppModel(testing: true, testLibraryURL: libraryURL)
        try wait { model.ready }
        let initialCount = model.state.clips.count
        try check(!model.state.preferences.recording, "No recording without consent")
        try check(model.state.preferences.recordingSound, "Sound defaults on")
        model.preference { $0.recordingSound = false }
        try wait { !model.state.preferences.recordingSound }
        var saved: Bool?
        model.savePhrase(title: "Audit phrase", text: "SparkleCopyQA-Audit A B\nC\tD", group: "日常") { saved = $0 }
        try wait { saved != nil }
        try check(saved == true && model.state.clips.count == initialCount + 1, "Phrase success follows durable write")
        let phrase = model.state.clips.first { $0.title == "Audit phrase" }!
        let disk = try LibraryStore(url: libraryURL)
        try check(disk.snapshot.clips.contains { $0.id == phrase.id }, "Completion implies disk persistence")
        saved = nil
        model.savePhrase(id: UUID(), title: "Missing", text: "must not resurrect", group: "") { saved = $0 }
        try wait { saved != nil }
        try check(saved == false && model.state.clips.count == initialCount + 1, "Stale edit does not create a replacement")
        model.message = nil; saved = nil
        model.savePhrase(title: "Missing group", text: "must not recreate group", group: "Deleted group") { saved = $0 }
        try wait { saved != nil }
        try check(saved == false && !model.state.phraseGroups.contains("Deleted group"), "Stale group rejected")
        model.message = nil
        model.edit { store in try store.transaction { state in
            try state.createGroup("Retained", scope: .favorites)
            if let i = state.clips.firstIndex(where: { $0.id == phrase.id }) { state.clips[i].favoriteGroup = "RETAINED" }
        } }
        model.toggleFavorite(phrase.id)
        try wait { model.state.clips.first { $0.id == phrase.id }?.favorite == true }
        try check(model.state.clips.first { $0.id == phrase.id }?.favoriteGroup == "Retained",
                  "Starring data saved by an older importer restores the local group spelling")
        model.createGroup("Audit favorites", scope: .favorites)
        try wait { model.state.favoriteGroups.contains("Audit favorites") }
        model.move(phrase.id, to: "Audit favorites", scope: .favorites)
        try wait { model.state.clips.first { $0.id == phrase.id }?.favoriteGroup == "Audit favorites" }
        saved = nil
        model.savePhrase(id: phrase.id, title: "Edited", text: "SparkleCopyQA-Audit edited", group: "日常") { saved = $0 }
        try wait { saved != nil }
        let edited = model.state.clips.first { $0.id == phrase.id }!
        try check(edited.favorite && edited.favoriteGroup == "Audit favorites" && edited.createdAt == phrase.createdAt, "Editing preserves favorite identity and original date")
        let image = model.state.clips.first { $0.kind == .image }!
        model.convertToPhrase(image)
        try wait { model.state.clips.contains { $0.isPhrase && $0.kind == .image } }
        let imagePhrase = model.state.clips.first { $0.isPhrase && $0.kind == .image }!
        saved = nil
        model.updatePhraseMetadata(imagePhrase.id, title: "Image phrase", group: "日常") { saved = $0 }
        try wait { saved != nil }
        let updatedImage = model.state.clips.first { $0.id == imagePhrase.id }!
        try check(updatedImage.items == imagePhrase.items && updatedImage.kind == .image, "Image metadata edit preserves payload")
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 2400, pixelsHigh: 1600, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        let png = bitmap.representation(using: .png, properties: [:])!
        let largeImage = Clip(kind: .image, title: "large fixture", text: "", source: "Audit", items: [[Representation(NSPasteboard.PasteboardType.png.rawValue, png)]])
        let preview = model.imagePreview(for: largeImage)
        let thumbnail = preview?.thumbnail
        try check(preview?.pixelSize == CGSize(width: 2400, height: 1600), "Preview reports the original image dimensions")
        try check(thumbnail?.size == NSSize(width: 600, height: 400), "Large image preview is bounded and preserves aspect ratio")
        try check(preview === model.imagePreview(for: largeImage) && largeImage.items[0][0].data == png, "Image cache reuses thumbnails without changing original data")
        let pb = NSPasteboard(name: .init("com.sparklecopy.audit.\(UUID())"))
        defer { pb.releaseGlobally() }
        let record = NSPasteboardItem(); record.setString("SparkleCopyQA-Audit captured", forType: .string)
        pb.writeObjects([record]); model.poll(userInitiated: true, pasteboard: pb)
        try wait { model.state.clips.contains { $0.text == "SparkleCopyQA-Audit captured" } }
        let countBeforeIgnored = model.state.clips.count
        pb.clearContents()
        let concealed = NSPasteboardItem(); concealed.setString("secret fixture", forType: .string)
        concealed.setString("1", forType: .init("org.nspasteboard.ConcealedType"))
        pb.writeObjects([concealed]); model.poll(userInitiated: true, pasteboard: pb); model.flush()
        try check(model.state.clips.count == countBeforeIgnored, "Concealed content ignored by actual capture path")
        model.copy(edited, mode: .withoutSpaces, pasteboard: pb)
        try check(pb.string(forType: .string) == "SparkleCopyQA-Auditedited", "Model pure-text transform")
        try check(pb.string(forType: .init("com.sparklecopy.own")) == "SparkleCopy", "Own clipboard marker")
        model.poll(userInitiated: true, pasteboard: pb); model.flush()
        try check(model.state.clips.count == countBeforeIgnored, "Own content is not re-recorded")
        model.copy(updatedImage, pasteboard: pb)
        try check(pb.data(forType: .png) == updatedImage.items.flatMap { $0 }.first { $0.type == NSPasteboard.PasteboardType.png.rawValue }?.data, "Image copy retains exact data")
        let bytesBeforeMissing = pb.data(forType: .png)
        let fileItem = NSPasteboardItem(); fileItem.setString(folder.appendingPathComponent("missing.txt").absoluteString, forType: .fileURL)
        let missing = try AppModel.capture([fileItem], source: "Audit")!
        model.copy(missing, pasteboard: pb)
        try check(model.message != nil && pb.data(forType: .png) == bytesBeforeMissing, "Inaccessible file does not destroy current clipboard")
        var unnamed = missing; unnamed.title = ""
        try check(title(unnamed) == "missing.txt", "Untitled file metadata falls back to filename")
        model.message = nil
        model.clearClipboardHistory()
        try wait { model.state.clips.allSatisfy { $0.favorite || $0.isPhrase } }
        try check(model.state.clips.contains { $0.id == edited.id } && model.state.clips.contains { $0.id == imagePhrase.id }, "Clear keeps favorite snippets and image payloads")
        let blockedURL = folder.appendingPathComponent("blocked/library.json")
        let blocked = AppModel(testing: true, testLibraryURL: blockedURL)
        try wait { blocked.ready }
        // Preserve the test library, then make only its destination unwritable.
        try FileManager.default.moveItem(at: blockedURL, to: blockedURL.deletingLastPathComponent().appendingPathComponent("preserved.json"))
        try FileManager.default.createDirectory(at: blockedURL, withIntermediateDirectories: false)
        let blockedCount = blocked.state.clips.count; saved = nil
        blocked.savePhrase(title: "Unsaved draft", text: "draft must be retained", group: "") { saved = $0 }
        try wait { saved != nil }
        try check(saved == false && blocked.message != nil && blocked.state.clips.count == blockedCount, "Write failure returns false without publishing mutation")
        let longText = String(repeating: "SparkleCopyQA-Audit 长文本 0123456789 abcdefghijklmnopqrstuvwxyz\n", count: 12_000)
        let hosting = NSHostingView(rootView: LongTextPreview(text: longText, fontSize: 13))
        hosting.frame = NSRect(x: 0, y: 0, width: 520, height: 320)
        let hostWindow = NSWindow(contentRect: hosting.frame, styleMask: .borderless, backing: .buffered, defer: false)
        hostWindow.contentView = hosting
        hosting.layoutSubtreeIfNeeded()
        func textView(in view: NSView) -> NSTextView? {
            if let text = view as? NSTextView { return text }
            for child in view.subviews { if let text = textView(in: child) { return text } }
            return nil
        }
        try wait { textView(in: hosting) != nil }
        let rendered = textView(in: hosting)!
        try check(rendered.string == longText && !rendered.isEditable && rendered.isSelectable, "Long native preview retains full selectable content")
        try check(rendered.layoutManager?.allowsNonContiguousLayout == true, "Long text uses lazy document layout")
        rendered.scrollToEndOfDocument(nil)
        try check(rendered.string.utf16.count == longText.utf16.count, "Scrolling long documents never truncates content")
        hostWindow.contentView = nil
        let keyView = LibraryKeyboard.KeyView(); keyView.observeMenus()
        let menu = NSMenu()
        NotificationCenter.default.post(name: NSMenu.didBeginTrackingNotification, object: menu)
        try check(!keyView.trackedMenus.isEmpty, "Popup menus suspend list key handling")
        NotificationCenter.default.post(name: NSMenu.didEndTrackingNotification, object: menu)
        try check(keyView.trackedMenus.isEmpty, "Menu dismissal restores list key handling")
        keyView.stopObservingMenus()
        for (language, expected) in [("zh-Hans", "刚刚"), ("zh-Hant", "剛剛"), ("en", "Just now")] {
            try check(RelativeClipTime.label(date: Date(), now: Date(), language: language) == expected, "Recent time respects selected language")
        }
        // Exercise a fresh Mac's permission states without changing system TCC.
        var inputAllowed = false
        let permissionURL = folder.appendingPathComponent("permission/library.json")
        let permissionModel = AppModel(testing: true, testLibraryURL: permissionURL, modifierAccessCheck: { inputAllowed })
        try wait { permissionModel.ready }
        try check(!permissionModel.showModifierPermissionPrompt, "Ordinary shortcuts never request Input Monitoring on startup")
        permissionModel.setShortcut("doubleCommand")
        try wait { permissionModel.state.preferences.shortcut == "doubleCommand" }
        try check(permissionModel.showModifierPermissionPrompt && !permissionModel.modifierAccess, "Choosing double Command explains permission on an unapproved Mac")
        try check(try LibraryStore(url: permissionURL).snapshot.preferences.shortcut == "doubleCommand", "Permission guidance follows durable shortcut selection")
        try check(permissionModel.shortcutHint == L("双击 Command · 待授权"), "Command hint never implies global readiness without permission")
        permissionModel.showModifierPermissionPrompt = false
        permissionModel.offerModifierPermissionIfNeeded()
        try check(!permissionModel.showModifierPermissionPrompt, "Deferring guidance does not repeatedly prompt in the same session")
        permissionModel.setShortcut("doubleOption")
        try wait { permissionModel.state.preferences.shortcut == "doubleOption" }
        try check(permissionModel.shortcutHint == L("双击 Option · 待授权"), "Option also shows pending permission")
        var registrations = 0
        permissionModel.onShortcutChanged = { registrations += 1 }
        inputAllowed = true; permissionModel.refreshModifierAccess()
        try check(permissionModel.modifierAccess && registrations == 1, "Granting access refreshes the listener once")
        try check(permissionModel.shortcutHint == L("双击 Option 呼出"), "Granted permission restores the configured shortcut hint")
        permissionModel.refreshModifierAccess()
        try check(registrations == 1, "Unchanged access does not churn registrations")
        permissionModel.shortcutFailed = true
        try check(permissionModel.shortcutHint == L("双击 Option · 未就绪"), "Listener creation failure is distinct from ready state")
        inputAllowed = false; permissionModel.refreshModifierAccess()
        try check(!permissionModel.modifierAccess && registrations == 2 && permissionModel.shortcutHint == L("双击 Option · 待授权"), "Revocation removes global readiness and requests registration refresh")
        permissionModel.shortcutFailed = false // Simulate successful registration after changing the combination.
        permissionModel.setShortcut("shiftCommandV")
        try wait { permissionModel.state.preferences.shortcut == "shiftCommandV" }
        try check(!permissionModel.showModifierPermissionPrompt && permissionModel.shortcutHint == "⇧⌘V " + L("呼出"), "Ordinary shortcut behavior is independent of Input Monitoring")
        permissionModel.setShortcut("doubleOption")
        try wait { permissionModel.state.preferences.shortcut == "doubleOption" }
        permissionModel.flush()
        let relaunched = AppModel(testing: true, testLibraryURL: permissionURL, modifierAccessCheck: { false })
        try wait { relaunched.ready }
        try check(relaunched.showModifierPermissionPrompt && !relaunched.modifierAccess, "Saved double shortcut offers guidance on a new unapproved session")
        relaunched.updateModifierAccess(true)
        try check(!relaunched.showModifierPermissionPrompt, "Authorization closes stale permission guidance")
        let approved = AppModel(testing: true, testLibraryURL: permissionURL, modifierAccessCheck: { true })
        try wait { approved.ready }
        try check(!approved.showModifierPermissionPrompt, "Previously authorized double shortcut does not prompt on launch")
        blocked.message = nil
        let blockedShortcut = blocked.state.preferences.shortcut
        blocked.setShortcut("doubleCommand")
        try wait { blocked.message != nil }
        try check(blocked.state.preferences.shortcut == blockedShortcut && !blocked.showModifierPermissionPrompt, "Failed preference save neither selects nor prompts for double shortcut")
        for language in ["zh-Hans", "zh-Hant", "en"] {
            Localization.language = language
            try check(L("双击 Command · 待授权") != L("双击 Command 呼出") && L("输入监控未允许，双击目前仅在 SparkleCopy 内可用。") != "", "Permission states have localized text")
        }
        // Independent regression probes: retain item order across formatted-only producers.
        let richParts = try ["SparkleCopyQA-first", "SparkleCopyQA-second"].map { text -> NSPasteboardItem in
            let attributed = NSAttributedString(string: text)
            let item = NSPasteboardItem()
            item.setData(try attributed.data(from: NSRange(location: 0, length: attributed.length), documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf]), forType: .rtf)
            return item
        }
        let multiRich = try AppModel.capture(richParts, source: "Independent audit")!
        try check(multiRich.text == "SparkleCopyQA-first\nSparkleCopyQA-second", "All RTF-only items contribute to readable text")
        model.copy(multiRich, mode: .plainText, pasteboard: pb)
        try check(pb.string(forType: .string) == "SparkleCopyQA-first\nSparkleCopyQA-second", "Plain-text copy retains every RTF-only item")
        let mixedPlain = NSPasteboardItem(); mixedPlain.setString("SparkleCopyQA-plain", forType: .string)
        let mixedRich = try AppModel.capture([mixedPlain, richParts[1]], source: "Independent audit")!
        try check(mixedRich.text == "SparkleCopyQA-plain\nSparkleCopyQA-second", "Mixed plain and RTF-only items retain order")
        model.copy(multiRich, pasteboard: pb)
        try check(pb.pasteboardItems?.count == 2 && pb.pasteboardItems?.last?.data(forType: .rtf) == multiRich.items.last?.first?.data, "Original copy preserves both formatted payloads")
        var legacyRich = multiRich; legacyRich.text = "SparkleCopyQA-first"; legacyRich.isPhrase = true
        model.edit { store in try store.transaction { $0.clips.append(legacyRich) } }
        try wait { model.state.clips.contains { $0.id == legacyRich.id } }
        let visibleLegacy = model.state.clips.first { $0.id == legacyRich.id }!
        try check(visibleLegacy.text == multiRich.text && visibleLegacy.items == legacyRich.items, "Legacy readable text is recovered without changing originals")
        try check(try LibraryStore(url: libraryURL).snapshot.clips.first { $0.id == legacyRich.id }?.text == legacyRich.text, "Read repair does not rewrite legacy data behind the user's back")
        saved = nil; model.savePhrase(id: legacyRich.id, title: "Preserved rich snippet", text: visibleLegacy.text, group: "") { saved = $0 }
        try wait { saved != nil }
        try check(saved == true && model.state.clips.first { $0.id == legacyRich.id }?.items == legacyRich.items, "Saving recovered text without edits preserves formatting and item boundaries")
        let urlParts = ["https://example.com/first", "https://example.com/second"].map { url -> NSPasteboardItem in
            let item = NSPasteboardItem(); item.setString(url, forType: .URL); return item
        }
        let multiURL = try AppModel.capture(urlParts, source: "Independent audit")!
        try check(multiURL.text == "https://example.com/first\nhttps://example.com/second", "Multiple URL-only items retain every link")
        model.copy(multiURL, mode: .plainText, pasteboard: pb)
        try check(pb.string(forType: .string) == multiURL.text, "Plain-text copy retains all native URLs")
        let mail = NSPasteboardItem(); mail.setString("mailto:qa@example.com", forType: .URL)
        try check(try AppModel.capture([mail], source: "Independent audit")?.kind == .link, "Non-HTTP native URL remains a link")
        let referenceURL = folder.appendingPathComponent("original.txt")
        try Data("SparkleCopyQA-file".utf8).write(to: referenceURL)
        let referenceItem = NSPasteboardItem(); referenceItem.setString(referenceURL.absoluteString, forType: .fileURL)
        let reference = try AppModel.capture([referenceItem], source: "Independent audit")!
        model.copy(reference, pasteboard: pb)
        try check((pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL])?.map(\.standardizedFileURL) == [referenceURL.standardizedFileURL], "Native file copy preserves file URL and sandbox writer")
        let movedURL = folder.appendingPathComponent("moved.txt")
        try FileManager.default.moveItem(at: referenceURL, to: movedURL)
        var filePhrase = reference; filePhrase.isPhrase = true; filePhrase.title = "My contract"; filePhrase.createdAt = .distantPast
        filePhrase.favorite = true; filePhrase.group = "日常"; filePhrase.favoriteGroup = "Audit favorites"
        model.edit { store in try store.transaction { $0.clips.append(filePhrase) } }
        try wait { model.state.clips.contains { $0.id == filePhrase.id } }
        let replacementItem = NSPasteboardItem(); replacementItem.setString(movedURL.absoluteString, forType: .fileURL)
        let replacement = try AppModel.capture([replacementItem], source: "Independent audit")!
        saved = nil; model.saveFileClip(replacement, replacing: filePhrase.id) { saved = $0 }
        try wait { saved != nil }
        let relinked = model.state.clips.first { $0.id == filePhrase.id }!
        try check(relinked.title == filePhrase.title && relinked.createdAt == filePhrase.createdAt && relinked.group == filePhrase.group && relinked.favoriteGroup == filePhrase.favoriteGroup && relinked.favorite, "Relinking preserves custom title, creation time and both grouping scopes")
        let beforeOwnFile = model.state.clips.count
        model.copy(replacement, pasteboard: pb); model.poll(userInitiated: true, pasteboard: pb)
        model.flush(); RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        try check(model.state.clips.count == beforeOwnFile, "User-initiated reads never re-record our file writes")
        pb.clearContents(); pb.writeObjects([movedURL as NSURL])
        model.poll(userInitiated: true, pasteboard: pb)
        try wait { model.state.clips.contains { !$0.isPhrase && $0.fingerprint == replacement.fingerprint } }
        try check(model.state.clips.count == beforeOwnFile + 1, "A later external file write is still recorded")
        saved = nil; model.saveFileClip(replacement, replacing: UUID()) { saved = $0 }
        try wait { saved != nil }
        try check(saved == false && model.state.clips.count == beforeOwnFile + 1, "Relinking a deleted record cannot resurrect it")
        model.message = nil
        let keyWindow = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 200), styleMask: .borderless, backing: .buffered, defer: false)
        let content = NSView(frame: NSRect(x: 0, y: 0, width: 300, height: 200))
        let input = NSTextView(frame: content.bounds); input.isFieldEditor = true
        content.addSubview(input); content.addSubview(keyView); keyWindow.contentView = content
        keyWindow.makeFirstResponder(input); keyView.handle = { _ in true }
        let enter = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 1, windowNumber: keyWindow.windowNumber, context: nil, characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36)!
        let space = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 1, windowNumber: keyWindow.windowNumber, context: nil, characters: " ", charactersIgnoringModifiers: " ", isARepeat: false, keyCode: 49)!
        try check(keyView.handleKeyEvent(space) != nil, "Typing a space in batch search stays with the field editor")
        input.setMarkedText("zhong", selectedRange: NSRange(location: 0, length: 5), replacementRange: NSRange(location: NSNotFound, length: 0))
        try check(input.hasMarkedText() && keyView.handleKeyEvent(enter) != nil, "Enter commits marked input instead of copying a result")
        input.unmarkText(); input.isFieldEditor = false; input.isEditable = false
        let down = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 2, windowNumber: keyWindow.windowNumber, context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: 125)!
        try check(keyView.handleKeyEvent(down) != nil, "Native preview keeps arrow navigation")
        keyWindow.contentView = nil
        input.isFieldEditor = true; input.isEditable = true
        keyWindow.contentView = content; keyWindow.makeFirstResponder(input)
        try check(keyView.handleKeyEvent(down) == nil && keyView.handleKeyEvent(enter) == nil, "Unmarked search still supports list navigation and copy")
        var commandCopies = 0
        keyView.copy = { commandCopies += 1; return true }
        func copyKey(_ modifiers: NSEvent.ModifierFlags = .command, window: NSWindow? = nil) -> NSEvent {
            NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 3,
                             windowNumber: (window ?? keyWindow).windowNumber, context: nil,
                             characters: "c", charactersIgnoringModifiers: "c", isARepeat: false, keyCode: 8)!
        }
        input.string = "search query"; input.setSelectedRange(NSRange(location: 0, length: 0))
        try check(keyView.handleKeyEvent(copyKey()) == nil && commandCopies == 1, "Command-C copies the chosen capsule while search has no text selection")
        input.setSelectedRange(NSRange(location: 0, length: 6))
        try check(keyView.handleKeyEvent(copyKey()) != nil && commandCopies == 1, "Command-C preserves native copying of selected search text")
        input.setSelectedRange(NSRange(location: 0, length: 0))
        input.setMarkedText("zhong", selectedRange: NSRange(location: 0, length: 0), replacementRange: NSRange(location: NSNotFound, length: 0))
        try check(keyView.handleKeyEvent(copyKey()) != nil, "Command-C leaves marked input to the text editor")
        input.unmarkText(); input.isFieldEditor = false
        try check(keyView.handleKeyEvent(copyKey()) != nil, "Command-C does not replace editable text commands")
        input.isEditable = false; input.setSelectedRange(NSRange(location: 0, length: 2))
        try check(keyView.handleKeyEvent(copyKey()) != nil, "Command-C preserves selected preview text")
        input.setSelectedRange(NSRange(location: 0, length: 0))
        try check(keyView.handleKeyEvent(copyKey()) == nil && commandCopies == 2, "Command-C copies a capsule when preview text is not selected")
        try check(keyView.handleKeyEvent(copyKey([.command, .shift])) != nil && keyView.handleKeyEvent(copyKey(.control)) != nil, "Other modified C shortcuts remain untouched")
        let otherWindow = NSWindow(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: false)
        try check(keyView.handleKeyEvent(copyKey(window: otherWindow)) != nil, "Command-C cannot copy from another window")
        let copyMenu = NSMenu(); keyView.trackedMenus.insert(ObjectIdentifier(copyMenu))
        try check(keyView.handleKeyEvent(copyKey()) != nil, "Command-C stays with an open menu")
        keyView.trackedMenus.removeAll(); keyView.copy = { false }
        try check(keyView.handleKeyEvent(copyKey()) != nil && commandCopies == 2, "An empty list leaves Command-C unhandled")
        final class SelectableContentView: NSView {
            var selection = NSRange(location: 20, length: 11)
            override var acceptsFirstResponder: Bool { true }
            override func accessibilitySelectedTextRange() -> NSRange { selection }
        }
        let selectableContent = SelectableContentView(frame: content.bounds)
        content.addSubview(selectableContent); keyWindow.makeFirstResponder(selectableContent)
        keyView.copy = { commandCopies += 1; return true }
        try check(keyView.handleKeyEvent(copyKey()) != nil && commandCopies == 2,
                  "Command-C preserves selections exposed by non-NSTextView content")
        try check(keyView.handleKeyEvent(down) != nil,
                  "Arrow keys remain with selected SwiftUI preview content")
        selectableContent.selection = NSRange(location: NSNotFound, length: 0)
        try check(keyView.handleKeyEvent(copyKey()) == nil && commandCopies == 3,
                  "Command-C still copies the record after a SwiftUI selection is cleared")
        keyWindow.contentView = nil
        for shortcut in ["shiftCommandV", "optionCommandV", "controlOptionV"] {
            permissionModel.state.preferences.shortcut = shortcut; permissionModel.shortcutFailed = true
            try check(permissionModel.shortcutHint == L("快捷键被占用，请选择其他组合。"), "Conflicting combinations never advertise a working shortcut")
            permissionModel.shortcutFailed = false
            try check(permissionModel.shortcutHint.contains(L("呼出")), "Successful combinations retain their normal hint")
        }
        // Ordering and portable data use the real serialized storage worker.
        let phrasesBefore = model.state.orderedClips(.phrases).map(\.id)
        model.reorder(phrasesBefore.last!, relativeTo: phrasesBefore.first!, after: false, scope: .phrases)
        try wait { model.state.orderedClips(.phrases).first?.id == phrasesBefore.last }
        try check(try LibraryStore(url: libraryURL).snapshot.phraseOrder == model.state.phraseOrder, "Manual order is durable before the UI publishes it")
        let exportURL = folder.appendingPathComponent("SparkleCopy-data.json")
        let transferDelegate = AppDelegate(model: model)
        saved = nil; model.exportData(to: exportURL) { saved = $0 }
        try check(transferDelegate.applicationShouldTerminate(NSApp) == .terminateCancel, "An accepted export finishes before quit is allowed")
        try wait { saved != nil }
        try check(saved == true && !model.dataTransferBusy, "Export reports durable file completion")
        var imported: LibraryArchive?
        model.readArchive(from: exportURL) { result in if case .success(let archive) = result { imported = archive } }
        try wait { imported != nil }
        try check(imported!.phraseOrder == model.state.phraseOrder && imported!.clips.allSatisfy { $0.bookmarks.isEmpty }, "Export retains order and excludes machine-specific grants")
        let restore = AppModel(testing: true, testLibraryURL: folder.appendingPathComponent("restore/library.json"))
        try wait { restore.ready }
        restore.edit { store in try store.transaction { state in
            state.clips = []; state.phraseGroups = []; state.favoriteGroups = []; state.phraseOrder = []; state.favoriteOrder = []
            state.preferences.language = "en"
        } }
        try wait { restore.state.clips.isEmpty && restore.state.preferences.language == "en" }
        saved = nil; restore.importData(imported!) { saved = $0 }
        let restoreDelegate = AppDelegate(model: restore)
        try check(restoreDelegate.applicationShouldTerminate(NSApp) == .terminateCancel, "An accepted import is protected during commit")
        try wait { saved != nil }
        try check(saved == true && !restore.dataTransferBusy && Set(restore.state.clips.map(\.id)) == Set(model.state.clips.map(\.id)), "Import restores every identity through the real model")
        try check(restore.state.phraseOrder == model.state.phraseOrder && restore.state.favoriteGroups == model.state.favoriteGroups && restore.state.preferences.language == "en", "Restoration retains grouping and sorting without changing preferences")
        try check(restoreDelegate.applicationShouldTerminate(NSApp) == .terminateNow, "Successful restore releases the quit guard")
        let restoredCount = restore.state.clips.count
        saved = nil; restore.importData(imported!) { saved = $0 }
        try wait { saved != nil }
        try check(saved == true && restore.state.clips.count == restoredCount, "Repeated model imports are idempotent")
        let libraryBytes = try Data(contentsOf: libraryURL)
        saved = nil; model.exportData(to: libraryURL) { saved = $0 }
        try wait { saved != nil }
        try check(saved == false && !model.dataTransferBusy && (try Data(contentsOf: libraryURL)) == libraryBytes, "Export refuses to overwrite the active library")
        try check(transferDelegate.applicationShouldTerminate(NSApp) == .terminateNow, "Transfer success and failure both release the quit guard")
        let blockedBeforeImport = blocked.state.clips.map(\.id)
        saved = nil; blocked.importData(imported!) { saved = $0 }
        try wait { saved != nil }
        try check(saved == false && !blocked.dataTransferBusy && blocked.state.clips.map(\.id) == blockedBeforeImport, "Failed import publishes no partial data and releases busy state")
        // Native drag presentation and scrolling, using isolated records and
        // real NSScrollView/NSView geometry without injecting desktop input.
        let dragModel = AppModel(testing: true, testLibraryURL: folder.appendingPathComponent("drag/library.json"))
        try wait { dragModel.ready }
        var dragClips: [Clip] = []
        for index in 0..<30 {
            var clip = Clip(kind: .text, title: "Drag \(index)", text: "Drag \(index)", source: "QA", items: [[Representation("public.utf8-plain-text", Data("Drag \(index)".utf8))]], now: Date(timeIntervalSince1970: Double(1000 + index)))
            clip.isPhrase = true; clip.favorite = true; dragClips.append(clip)
        }
        dragModel.edit { store in try store.transaction { $0.clips = dragClips; $0.phraseOrder = dragClips.map(\.id); $0.favoriteOrder = dragClips.reversed().map(\.id); $0.preferences.recording = false } }
        try wait { dragModel.state.clips.count == 30 }
        final class DragDocument: NSView { override var isFlipped: Bool { true } }
        let dragWindow = NSWindow(contentRect: NSRect(x: -2000, y: -2000, width: 300, height: 200), styleMask: .borderless, backing: .buffered, defer: false)
        dragWindow.isReleasedWhenClosed = false
        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 300, height: 200))
        let document = DragDocument(frame: NSRect(x: 0, y: 0, width: 300, height: 1800)); scroll.documentView = document
        dragWindow.contentView = scroll
        let owner = UUID(), coordinator = dragModel.clipDragCoordinator
        var dragRows: [ClipDragRow] = []
        for (index, clip) in dragClips.enumerated() {
            let frame = NSRect(x: 0, y: index * 60, width: 300, height: 55)
            let pill = NSView(frame: frame); pill.wantsLayer = true
            pill.layer?.backgroundColor = NSColor.controlBackgroundColor.cgColor; pill.layer?.cornerRadius = 11
            let label = NSTextField(labelWithString: clip.title); label.frame = NSRect(x: 12, y: 18, width: 260, height: 22); pill.addSubview(label); document.addSubview(pill)
            let row = ClipDragRow(frame: frame); row.id = clip.id; row.owner = owner; row.scope = .phrases
            document.addSubview(row); coordinator.register(row); dragRows.append(row)
        }
        scroll.layoutSubtreeIfNeeded(); scroll.displayIfNeeded()
        let dragStart = CGPoint(x: 60, y: 20), draggedID = dragClips[0].id
        coordinator.changed(id: draggedID, owner: owner, start: dragStart, translation: CGSize(width: 0, height: 38))
        let lifted = coordinator.auditPresentation
        try check(lifted.lifted && lifted.image?.size == NSSize(width: 300, height: 55), "Drag lifts an image of the entire capsule")
        try check(lifted.marker != nil && lifted.target == dragClips[1].id && lifted.after == false, "The gap between capsules is an immediate insertion target")
        for index in 1...3 {
            coordinator.changed(id: draggedID, owner: owner, start: dragStart, translation: CGSize(width: 0, height: Double(index * 60) - 22.5))
            try check(coordinator.auditPresentation.marker != nil, "Every visible inter-row gap has a marker")
        }
        coordinator.changed(id: draggedID, owner: owner, start: dragStart, translation: CGSize(width: 400, height: 30))
        try check(coordinator.auditPresentation.marker == nil && coordinator.auditPresentation.target == nil, "Outside-list pointer clears the drop preview immediately")
        let beforeCancelled = dragModel.state.phraseOrder
        coordinator.ended(id: draggedID, owner: owner, start: dragStart, translation: CGSize(width: 400, height: 30))
        dragModel.flush(); RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        try check(dragModel.state.phraseOrder == beforeCancelled && !coordinator.auditPresentation.lifted && !dragModel.suppressReorderClick, "Cancelled drag restores presentation and copy behavior without saving")
        coordinator.changed(id: draggedID, owner: owner, start: dragStart, translation: CGSize(width: 0, height: 178))
        try wait { scroll.contentView.bounds.minY > 40 }
        try check(coordinator.auditPresentation.lifted, "Edge autoscroll runs while the capsule is lifted")
        coordinator.unregister(dragRows[0]); dragRows[0].removeFromSuperview()
        coordinator.changed(id: draggedID, owner: owner, start: dragStart, translation: CGSize(width: 0, height: 170))
        try check(coordinator.auditPresentation.target != nil && coordinator.auditPresentation.marker != nil, "Virtualizing the original cell does not cancel a long drag")
        coordinator.ended(id: draggedID, owner: owner, start: dragStart, translation: CGSize(width: 0, height: 170))
        try wait { dragModel.state.phraseOrder != beforeCancelled }
        try check(try LibraryStore(url: folder.appendingPathComponent("drag/library.json")).snapshot.phraseOrder == dragModel.state.phraseOrder, "Scrolling drop commits the shown insertion atomically")
        let dragContents = dragModel.state.clips.map(\.fingerprint), favoriteOrder = dragModel.state.favoriteOrder
        dragModel.restoreDefaultOrder(.phrases)
        try wait { dragModel.state.phraseOrder.isEmpty }
        try check(dragModel.state.favoriteOrder == favoriteOrder && dragModel.state.clips.map(\.fingerprint) == dragContents, "Default-order reset affects only the chosen page, preserving contents and the other page")
        try check(try LibraryStore(url: folder.appendingPathComponent("drag/library.json")).snapshot.phraseOrder.isEmpty, "Default-order reset is durable across relaunch")
        for row in dragRows { coordinator.unregister(row) }
        dragWindow.contentView = nil; dragWindow.close(); dragModel.flush()
        restore.flush()
        model.flush(); blocked.flush(); permissionModel.flush(); relaunched.flush(); approved.flush()
        print("MODEL AUDIT CHECKS PASSED: \(checks)")
    }
}

extension AuditChecks {
    /// Exercise real mounted list views and the serialized capture path with a
    /// full library. All content is synthetic; only a named clipboard is used.
    @MainActor static func selectionCopyChecks() throws {
        var checks = 0
        func check(_ condition: Bool, _ label: String) throws {
            guard condition else { throw NSError(domain: "SparkleCopySelectionCopy", code: 1, userInfo: [NSLocalizedDescriptionKey: label]) }
            checks += 1
        }
        func wait(_ condition: () -> Bool) throws {
            let deadline = Date().addingTimeInterval(8)
            while !condition(), Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.005)) }
            guard condition() else { throw NSError(domain: "SparkleCopySelectionCopy", code: 2) }
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("SparkleCopy-Selection-\(UUID())/library.json")
        let model = AppModel(testing: true, testLibraryURL: url)
        try wait { model.ready }
        model.preference { $0.recording = true; $0.recordingSound = false; $0.closeAfterCopy = true }
        try wait { model.isRecording && !model.state.preferences.recordingSound }
        let board = NSPasteboard(name: .init("com.sparklecopy.selection.\(UUID())"))
        defer { board.releaseGlobally() }
        let initial = model.state.clips.count
        let originalData = try Data(contentsOf: url)
        let source = model.state.clips.first { $0.kind == .text && !$0.isPhrase }!
        var completions = 0
        model.onCopy = { completions += 1 }
        let selection = NSAttributedString(string: "  SparkleCopyQA 🪩局部\n文字  ", attributes: [.font: NSFont.boldSystemFont(ofSize: 15)])
        board.setString("previous content", forType: .string)
        try check(model.copySelection(selection, pasteboard: board) && board.string(forType: .string) == selection.string,
                  "A selection replaces the clipboard completely on the first copy")
        try check(completions == 1, "The first selection copy uses the existing panel dismissal callback once")
        model.flush()
        try check(model.state.clips.count == initial && (try? Data(contentsOf: url)) == originalData,
                  "A partial copy never adds or changes history, including when recording is enabled")
        let selectedRTF = board.data(forType: .rtf)
        let rich = selectedRTF.flatMap { try? NSAttributedString(data: $0, options: [.documentType: NSAttributedString.DocumentType.rtf], documentAttributes: nil) }
        try check(rich?.string == selection.string && rich?.attribute(.font, at: 0, effectiveRange: nil) != nil,
                  "Selection copy retains exact Unicode, whitespace, line breaks and rich text")
        try check(board.string(forType: .init("com.sparklecopy.own")) == "SparkleCopy",
                  "Partial clipboard writes carry the marker that excludes them from history")
        model.poll(userInitiated: true, pasteboard: board); model.flush()
        try check(model.state.clips.count == initial && (try? Data(contentsOf: url)) == originalData,
                  "Forced polling after a partial copy also leaves history unchanged")
        model.copySelection(selection, pasteboard: board)
        model.flush(); RunLoop.main.run(until: Date().addingTimeInterval(0.03))
        try check(model.state.clips.count == initial && completions == 2, "Repeated partial copies do not add history entries")
        model.preference { $0.recording = false; $0.closeAfterCopy = false; $0.plainText = true }
        try wait { !model.isRecording && !model.state.preferences.closeAfterCopy && model.state.preferences.plainText }
        let paused = NSAttributedString(string: "SparkleCopyQA paused selection")
        model.copySelection(paused, pasteboard: board); model.flush()
        try check(board.string(forType: .string) == paused.string && board.data(forType: .rtf) == nil,
                  "Plain-text preference also applies to partial copies")
        try check(model.state.clips.count == initial && completions == 2,
                  "Paused recording and disabled auto-close remain effective for partial copies")
        let beforeEmpty = board.changeCount
        try check(!model.copySelection(NSAttributedString(string: ""), pasteboard: board) && board.changeCount == beforeEmpty,
                  "An empty selection never clears the clipboard or closes the panel")
        model.copy(source, pasteboard: board); model.poll(userInitiated: true, pasteboard: board); model.flush()
        try check(model.state.clips.count == initial && completions == 2,
                  "Whole-record copying keeps its existing recording and dismissal behavior")
        final class PreviewSelectionView: NSView {
            var selected = "SparkleCopyQA first key 🪩"
            override var acceptsFirstResponder: Bool { true }
            override func accessibilitySelectedTextRange() -> NSRange { NSRange(location: 0, length: selected.utf16.count) }
            override func accessibilitySelectedText() -> String? { selected }
        }
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 320, height: 200), styleMask: .borderless, backing: .buffered, defer: false)
        let content = NSView(frame: window.frame); let text = PreviewSelectionView(frame: content.bounds)
        text.setAccessibilityRole(.staticText)
        let keys = LibraryKeyboard.KeyView(); content.addSubview(text); content.addSubview(keys); window.contentView = content; window.makeFirstResponder(text)
        var routed = 0; var whole = 0
        keys.copySelection = { value in routed += 1; model.copySelection(value, pasteboard: board) }
        keys.copy = { whole += 1; return true }
        let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 1, windowNumber: window.windowNumber, context: nil, characters: "c", charactersIgnoringModifiers: "c", isARepeat: false, keyCode: 8)!
        try check(keys.handleKeyEvent(event) == nil && routed == 1 && whole == 0 && board.string(forType: .string) == text.selected,
                  "One Command-C routes a native preview selection directly to a successful copy")
        window.makeFirstResponder(nil)
        board.setString("old clipboard", forType: .string)
        try check(keys.handleKeyEvent(event) == nil && routed == 2 && whole == 0 && board.string(forType: .string) == text.selected,
                  "A visible preview selection still copies on the first key after the panel loses its text responder")
        text.selected = ""
        try check(keys.handleKeyEvent(event) == nil && routed == 2 && whole == 1,
                  "Command-C without a selection still routes to the chosen record")
        let editor = NSTextView(frame: content.bounds); editor.string = "search text"; editor.isFieldEditor = true
        content.addSubview(editor); window.makeFirstResponder(editor); editor.setSelectedRange(NSRange(location: 0, length: 6))
        try check(keys.handleKeyEvent(event) != nil && routed == 2 && whole == 1,
                  "Copying selected search text is kept outside the preview-copy workflow")
        var handledKeys: [UInt16] = []
        keys.handle = { handledKeys.append($0); return true }
        func arrow(_ code: UInt16, _ modifiers: NSEvent.ModifierFlags = []) -> NSEvent {
            NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 2,
                             windowNumber: window.windowNumber, context: nil, characters: "", charactersIgnoringModifiers: "",
                             isARepeat: false, keyCode: code)!
        }
        editor.setSelectedRange(NSRange(location: 3, length: 0))
        try check(keys.handleKeyEvent(arrow(123)) != nil && keys.handleKeyEvent(arrow(124)) != nil && handledKeys.isEmpty,
                  "Left and right stay with a search field even without selected text")
        try check(keys.handleKeyEvent(arrow(125)) == nil && handledKeys == [125], "Down still navigates from search")
        editor.setMarkedText("拼", selectedRange: NSRange(location: 1, length: 0), replacementRange: NSRange(location: NSNotFound, length: 0))
        try check(editor.hasMarkedText() && keys.handleKeyEvent(arrow(125)) != nil && keys.handleKeyEvent(arrow(123)) != nil,
                  "Composing text keeps its own arrow keys")
        editor.unmarkText()
        window.makeFirstResponder(nil)
        try check(keys.handleKeyEvent(arrow(124, .shift)) != nil && keys.handleKeyEvent(arrow(124)) == nil && handledKeys == [125, 124],
                  "Only unmodified list arrows are forwarded")
        window.contentView = nil
        let stableText = PreviewTextView(frame: .zero); stableText.isEditable = false
        let stableSource = NSAttributedString(string: "SparkleCopyQA stable selection", attributes: [.font: NSFont.systemFont(ofSize: 13)])
        stableText.display(stableSource); stableText.setSelectedRange(NSRange(location: 5, length: 8))
        stableText.textStorage?.addAttribute(.kern, value: 0, range: NSRange(location: 0, length: stableSource.length))
        stableText.display(NSAttributedString(attributedString: stableSource))
        try check(stableText.selectedRange() == NSRange(location: 5, length: 8),
                  "An unchanged preview source preserves selection across view updates and normalized attributes")
        stableText.display(NSAttributedString(string: "changed"))
        try check(stableText.string == "changed" && NSMaxRange(stableText.selectedRange()) <= stableText.string.utf16.count,
                  "A changed preview source replaces the text without retaining an invalid selection")
        model.preference { $0.recording = true; $0.closeAfterCopy = true; $0.plainText = false }
        try wait { model.isRecording && model.state.preferences.closeAfterCopy && !model.state.preferences.plainText }
        let beforeStress = try Data(contentsOf: url), beforeCompletions = completions
        var attempts = 0, wholeFallbacks = 0
        func configure(_ window: NSWindow) -> PreviewTextView {
            let root = NSView(frame: NSRect(x: 0, y: 0, width: 360, height: 240))
            let native = PreviewTextView(frame: root.bounds); native.isEditable = false; native.isSelectable = true
            let keys = LibraryKeyboard.KeyView()
            keys.copySelection = { model.copySelection($0, pasteboard: board) }
            keys.copy = { wholeFallbacks += 1; return true }
            native.onCopySelection = { model.copySelection($0, pasteboard: board) }
            root.addSubview(native); root.addSubview(keys); window.contentView = root; window.makeFirstResponder(native)
            return native
        }
        func prepare(_ native: PreviewTextView, _ index: Int) -> String {
            let selected = "SparkleCopyQA Once \(index) 🪩 局部\n\t "
            native.string = "before-" + selected + "-after"
            native.setSelectedRange(NSRange(location: 7, length: selected.utf16.count))
            board.clearContents(); board.setString("previous value \(index)", forType: .string)
            return selected
        }
        let copyWindows: [NSWindow] = [
            ClipboardWindow(contentRect: .zero, styleMask: .titled, backing: .buffered, defer: false),
            ClipboardPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        ]
        for copyWindow in copyWindows {
            let native = configure(copyWindow)
            for i in 0..<60 {
                let expected = prepare(native, i)
                if i.isMultiple(of: 2) { copyWindow.makeFirstResponder(nil) } else { copyWindow.makeFirstResponder(native) }
                let key = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command, timestamp: Double(i + 1), windowNumber: copyWindow.windowNumber, context: nil, characters: "c", charactersIgnoringModifiers: "c", isARepeat: false, keyCode: 8)!
                try check(copyWindow.performKeyEquivalent(with: key) && board.string(forType: .string) == expected,
                          "The window key-equivalent path copies the current native range on its first event")
                attempts += 1
            }
            for i in 60..<90 {
                let expected = prepare(native, i); native.copy(nil)
                try check(board.string(forType: .string) == expected, "The native menu copy action uses the same first-copy workflow")
                attempts += 1
            }
            copyWindow.contentView = nil
        }
        final class WindowlessKeyCopyCheck: NSWindow { override var isKeyWindow: Bool { true } }
        let keyWindow = WindowlessKeyCopyCheck(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: false)
        let native = configure(keyWindow)
        for i in 0..<60 {
            let expected = prepare(native, i)
            let key = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command, timestamp: Double(i + 1), windowNumber: 0, context: nil, characters: "c", charactersIgnoringModifiers: "c", isARepeat: false, keyCode: 8)!
            try check(LibraryKeyboard.performCopy(in: keyWindow, event: key) && board.string(forType: .string) == expected,
                      "Windowless Command-C events still reach the current key window once")
            attempts += 1
        }
        keyWindow.contentView = nil
        model.poll(userInitiated: true, pasteboard: board); model.flush()
        try check(wholeFallbacks == 0 && completions == beforeCompletions + attempts,
                  "Every selection copy completes once and never falls back to whole-record copying")
        try check(model.state.clips.count == initial && (try? Data(contentsOf: url)) == beforeStress,
                  "Repeated native and window copies cannot mutate history while recording is enabled")
        model.state.preferences.recording = false
        print("FIRST COPY ROUTING STRESS PASSED: \(attempts)")
        print("SELECTION COPY FLOW CHECKS PASSED: \(checks)")
    }
    @MainActor static func historyRefreshChecks() throws {
        func require(_ value: Bool, _ label: String) throws {
            guard value else { throw NSError(domain: "SparkleCopyHistoryRefresh", code: 1, userInfo: [NSLocalizedDescriptionKey: label]) }
        }
        func wait(_ label: String = "History refresh completion", _ condition: () -> Bool) throws {
            let end = Date().addingTimeInterval(10)
            while !condition(), Date() < end { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
            try require(condition(), label)
        }
        func descendants<T: NSView>(_ root: NSView, _ type: T.Type) -> [T] {
            (root as? T).map { [$0] } ?? root.subviews.flatMap { descendants($0, type) }
        }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("SparkleCopy-HistoryRefresh-\(UUID())")
        let model = AppModel(testing: true, testLibraryURL: folder.appendingPathComponent("library.json"), modifierAccessCheck: { true })
        try wait { model.ready }
        let start = Date().addingTimeInterval(-300)
        let records = (0..<200).map { i in
            Clip(kind: .text, title: "History \(i)", text: "SparkleCopyQA-History-\(i)", source: "Refresh Audit",
                 items: [[Representation("public.utf8-plain-text", Data("SparkleCopyQA-History-\(i)".utf8))]], now: start.addingTimeInterval(Double(i)))
        }
        model.edit { store in try store.transaction { state in
            state.clips = records; state.preferences.maxHistory = 200; state.preferences.recordingSound = false
        } }
        try wait { model.state.clips.count == 200 }
        let pb = NSPasteboard(name: .init("com.sparklecopy.refresh.\(UUID())"))
        defer { pb.releaseGlobally() }
        // Prime the board change counter before subscribing, then exercise the
        // same no-change polling path as opening an already-current window.
        pb.setString("SparkleCopyQA-History-199", forType: .string)
        model.poll(userInitiated: true, pasteboard: pb); model.flush()
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        model.state.preferences.recording = true
        var publishes = 0
        let subscription = model.objectWillChange.sink { publishes += 1 }
        for _ in 0..<10 { model.poll(pasteboard: pb); model.refreshModifierAccess() }
        subscription.cancel(); model.state.preferences.recording = false
        try require(publishes == 0, "Unchanged permission and clipboard state do not publish redraws")
        try require(SparkleTheme.icon === SparkleTheme.icon, "App icon is reused")
        for layout in [0, 1, 2] { // main, vertical panel, horizontal panel
            var layoutSaved: Bool?
            model.edit(completion: { layoutSaved = $0 }) { store in try store.transaction { $0.preferences.horizontal = layout == 2 } }
            try wait { layoutSaved != nil }; try require(layoutSaved == true, "Layout preference is durable")
            let size = layout == 0 ? NSSize(width: 864, height: 576) : layout == 1 ? NSSize(width: 620, height: 430) : NSSize(width: 820, height: 294)
            let window = NSWindow(contentRect: NSRect(origin: NSPoint(x: -5000, y: -5000), size: size), styleMask: .borderless, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            let host = NSHostingView(rootView: LibraryView(model: model, page: .history, compact: layout != 0))
            window.contentView = host; host.frame.size = size; host.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.1))
            let keyboards = descendants(host, LibraryKeyboard.KeyView.self)
            try require(keyboards.count == 1, "Mounted history keyboard")
            _ = keyboards[0].handle(125) // Keep an older item explicitly selected.
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
            let scrolls = descendants(host, NSScrollView.self)
            try require(!scrolls.isEmpty, "Mounted native history scroll view")
            let list = scrolls[0]
            func scrollAway() {
                // Use the actual list keyboard/SwiftUI scroll path so framework
                // scroll state stays in sync with the native clip view.
                for _ in 0..<15 {
                    _ = keyboards[0].handle(125)
                    RunLoop.main.run(until: Date().addingTimeInterval(0.01))
                }
            }
            func atStart() -> Bool { layout == 2 ? list.contentView.bounds.minX <= 15 : list.contentView.bounds.minY <= 15 }
            scrollAway(); try require(!atStart(), "Fixture really scrolled away from newest")
            let marker = "SparkleCopyQA-History-Latest-\(layout)"
            pb.clearContents(); pb.setString(marker, forType: .string)
            model.poll(userInitiated: true, pasteboard: pb)
            try wait { model.state.clips.contains { $0.text == marker } }
            host.layoutSubtreeIfNeeded()
            try require(model.state.clips.count == 200, "Rolling limit remains 200")
            try wait("New capture reveals newest after a full list rolls over", atStart)
            if let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
                host.cacheDisplay(in: host.bounds, to: bitmap)
                let path = folder.appendingPathComponent("history-layout-\(layout).png")
                try bitmap.representation(using: .png, properties: [:])!.write(to: path)
                print("QA_HISTORY_SNAPSHOT \(path.path)")
            }
            scrollAway(); try require(!atStart(), "Reopen fixture scrolled away")
            NotificationCenter.default.post(name: layout == 0 ? .copyMainShown : .copyPanelShown, object: nil)
            try wait("Reopening history reveals newest without another clipboard change", atStart)
            print("QA_HISTORY_REVEAL layout=\(layout) origin=\(list.contentView.bounds.origin)")
            window.contentView = nil; window.close()
        }
        if let raw = ProcessInfo.processInfo.environment["SPARKLECOPY_REFRESH_UI_SESSION"], let session = UUID(uuidString: raw) {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("SparkleCopy-UI-\(session)/library.json")
            let seed = try LibraryStore(url: url)
            try seed.transaction { $0 = model.state; $0.preferences.horizontal = false }
            print("QA_REFRESH_UI_SESSION \(session.uuidString)")
        }
        print("HISTORY REFRESH CHECKS PASSED: idle publications, rolling 200, main, vertical, horizontal")
    }
}

extension AuditChecks {
    @MainActor static func fileRelocationChecks() throws {
        func require(_ value: Bool, _ label: String) throws {
            guard value else { throw NSError(domain: "SparkleCopyRelocation", code: 1, userInfo: [NSLocalizedDescriptionKey: label]) }
        }
        func wait(_ condition: () -> Bool) throws {
            let deadline = Date().addingTimeInterval(8)
            while !condition(), Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.005)) }
            try require(condition(), "Relocation storage completion")
        }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("SparkleCopy-Relocation-\(UUID())")
        var model = AppModel(testing: true, testLibraryURL: folder.appendingPathComponent("library.json"))
        try wait { model.ready }
        let pb = NSPasteboard(name: .init("com.sparklecopy.relocation.\(UUID())"))
        defer { pb.releaseGlobally() }
        for directory in [false, true] {
            let original = folder.appendingPathComponent(directory ? "原目录" : "原文件.txt")
            let renamed = folder.appendingPathComponent(directory ? "改名目录" : "改名文件.txt")
            if directory { try FileManager.default.createDirectory(at: original, withIntermediateDirectories: true) }
            else { try Data("SparkleCopy relocation fixture".utf8).write(to: original) }
            let item = NSPasteboardItem(); item.setString(original.absoluteString, forType: .fileURL)
            let captured = try AppModel.capture([item], source: "Relocation Audit")!
            var saved: Bool?
            model.saveFileClip(captured) { saved = $0 }; try wait { saved != nil }
            try require(saved == true, "Save original file reference")
            let stored = model.state.clips.first { $0.id == captured.id }!
            try FileManager.default.moveItem(at: original, to: renamed)
            var stale = false
            let resolved = try URL(resolvingBookmarkData: stored.bookmarks[0], options: [.withSecurityScope, .withoutUI], relativeTo: nil, bookmarkDataIsStale: &stale)
            try require(stale && resolved.standardizedFileURL == renamed.standardizedFileURL, "Fixture resolves a stale bookmark after rename")
            pb.clearContents(); pb.setString("previous clipboard", forType: .string)
            model.message = nil; model.copy(stored, pasteboard: pb)
            let copied = pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]
            try require(model.message == nil && copied?.map(\.standardizedFileURL) == [renamed.standardizedFileURL], "Renamed reference copies the resolved file or directory")
            model.flush()
            let reopened = AppModel(testing: true, testLibraryURL: folder.appendingPathComponent("library.json"))
            try wait { reopened.ready }
            let after = reopened.state.clips.first { $0.id == stored.id }!
            try require(after.items == stored.items && after.createdAt == stored.createdAt && after.title == stored.title, "Bookmark refresh preserves reference metadata")
            var renewedStale = false
            _ = try URL(resolvingBookmarkData: after.bookmarks[0], options: [.withSecurityScope, .withoutUI], relativeTo: nil, bookmarkDataIsStale: &renewedStale)
            try require(!renewedStale && after.bookmarks != stored.bookmarks, "Moved bookmark is renewed on disk")
            reopened.copy(after, pasteboard: pb)
            try require(reopened.message == nil && (pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL])?.first?.standardizedFileURL == renamed.standardizedFileURL, "Renamed reference still copies after restart")
            let movedAgain = folder.appendingPathComponent(directory ? "再次移动目录" : "再次移动文件.txt")
            try FileManager.default.moveItem(at: renamed, to: movedAgain)
            if directory { try FileManager.default.createDirectory(at: renamed, withIntermediateDirectories: true) }
            else { try Data("different replacement file".utf8).write(to: renamed) }
            pb.clearContents(); pb.setString("keep previous clipboard", forType: .string)
            reopened.message = nil; reopened.copy(after, pasteboard: pb)
            try require(reopened.message != nil && pb.string(forType: .string) == "keep previous clipboard", "Reused path cannot silently copy a different file")
            // Re-selection confirms the changed file while retaining the entry.
            let replacementItem = NSPasteboardItem(); replacementItem.setString(renamed.absoluteString, forType: .fileURL)
            let replacement = try AppModel.capture([replacementItem], source: "Relink Audit")!
            saved = nil; reopened.message = nil
            reopened.saveFileClip(replacement, replacing: after.id) { saved = $0 }; try wait { saved != nil }
            try require(saved == true, "Re-selection saves confirmed replacement")
            reopened.copy(reopened.state.clips.first { $0.id == after.id }!, pasteboard: pb)
            try require(reopened.message == nil && (pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL])?.first?.standardizedFileURL == renamed.standardizedFileURL, "Confirmed replacement can be copied")
            model = reopened
        }
        print("FILE RELOCATION CHECKS PASSED: files, directories, stale grants, refresh, reload, reused paths, re-selection")
    }
}

extension AuditChecks {
    /// Independent cases found by tracing producer formats and recording state transitions.
    @MainActor static func boundaryChecks() throws {
        var failures: [String] = []
        func check(_ value: Bool, _ name: String) {
            print("BOUNDARY \(value ? "PASS" : "FAIL"): \(name)")
            if !value { failures.append(name) }
        }
        func wait(_ condition: () -> Bool) throws {
            let end = Date().addingTimeInterval(10)
            while !condition(), Date() < end { RunLoop.main.run(until: Date().addingTimeInterval(0.005)) }
            guard condition() else { throw LibraryError.missing }
        }
        let html = NSPasteboardItem()
        let htmlData = Data("<html><head><meta charset=\"utf-8\"></head><body><p>SparkleCopyQA-24 <b>HTML</b> &amp; 中文</p><p>第二段<br>末行</p></body></html>".utf8)
        html.setData(htmlData, forType: .html)
        let captured = try AppModel.capture([html], source: "HTML-only producer")
        check(captured?.text == "SparkleCopyQA-24 HTML & 中文\n第二段\n末行", "HTML-only content is recorded with readable paragraph boundaries")
        let plain = NSPasteboardItem(); plain.setString("first", forType: .string)
        let mixed = try AppModel.capture([plain, html], source: "Mixed producer")
        check(mixed?.text == "first\nSparkleCopyQA-24 HTML & 中文\n第二段\n末行", "Mixed items do not lose the HTML-only tail")
        for (markup, expected) in [
            ("<p>A &copy; &#x1F642; &nbsp; B</p>", "A © 🙂 \u{00a0} B"),
            ("<p>one<p>two<br>three", "one\ntwo\nthree"),
            ("<div>A<br><br>B<br></div>", "A\n\nB\n"),
            ("<br>A", "\nA"),
            ("<pre>A  B\n C\tD</pre>", "A  B\n C\tD"),
            ("<table><tr><td>A</td><td>B</td></tr><tr><td>C</td></tr></table>", "A B\nC"),
            ("<head><title>omit</title></head><script>omit</script><style>omit</style><p hidden>omit</p><p>keep<img src='https://example.invalid/image'><iframe src='file:///etc/passwd'>omit</iframe></p>", "keep")
        ] {
            let item = NSPasteboardItem(); item.setData(Data(markup.utf8), forType: .html)
            check(try AppModel.capture([item], source: "HTML boundary")?.text == expected, "HTML entities, fragments, structure or inert resources: \(expected)")
        }
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("SparkleCopy-Boundary-\(UUID())")
        let model = AppModel(testing: true, testLibraryURL: root.appendingPathComponent("library.json"))
        try wait { model.ready }
        let pb = NSPasteboard(name: .init("com.sparklecopy.boundary.\(UUID())"))
        defer { pb.releaseGlobally() }
        if let captured {
            model.copy(captured, pasteboard: pb)
            check(pb.data(forType: .html) == htmlData, "Original HTML bytes survive copying")
            model.copy(captured, mode: .plainText, pasteboard: pb)
            check(pb.string(forType: .string) == captured.text && pb.data(forType: .html) == nil, "HTML plain-text copy removes markup only")
        }
        model.preference { $0.recording = true; $0.recordingSound = false }
        try wait { model.state.preferences.recording }
        // The disk completion cannot run on the main queue until we return.
        // A timer/event already pending at the user's pause must respect that pause.
        model.setRecording(false)
        check(model.recordingStatus == "记录已暂停", "Pause takes effect before the asynchronous preference save returns")
        let afterPause = NSPasteboardItem(); afterPause.setString("SparkleCopyQA-24-after-pause", forType: .string)
        pb.clearContents(); pb.writeObjects([afterPause])
        model.poll(pasteboard: pb); model.flush()
        try wait { !model.state.preferences.recording }
        RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        check(!model.state.clips.contains { $0.text == "SparkleCopyQA-24-after-pause" }, "Pending poll cannot record content after pause")
        model.setRecording(true, pasteboard: pb); model.setRecording(false, pasteboard: pb)
        model.flush(); RunLoop.main.run(until: Date().addingTimeInterval(0.03))
        check(!model.isRecording && !model.state.preferences.recording && !model.state.clips.contains { $0.text == "SparkleCopyQA-24-after-pause" }, "A cancelled start cannot read later clipboard contents")
        model.setRecording(true, pasteboard: pb)
        try wait { model.isRecording }
        model.flush()
        check(try !LibraryStore(url: root.appendingPathComponent("library.json")).snapshot.clips.contains { $0.text == "SparkleCopyQA-24-after-pause" }, "Resuming must not collect the last copy made while paused")
        pb.clearContents(); pb.setString("new-after-resume", forType: .string)
        model.poll(pasteboard: pb)
        try wait { model.state.clips.contains { $0.text == "new-after-resume" } }
        check(try LibraryStore(url: root.appendingPathComponent("library.json")).snapshot.preferences.recording, "Resuming recording persists consent before capture")
        model.setRecording(false, pasteboard: pb)
        try wait { !model.state.preferences.recording }
        if var legacy = mixed {
            legacy.text = "first"; legacy.isPhrase = true
            model.edit { store in try store.transaction { $0.clips.append(legacy) } }
            try wait { model.state.clips.contains { $0.id == legacy.id } }
            check(model.state.clips.first { $0.id == legacy.id }?.text == mixed?.text, "Legacy mixed HTML text is recovered from retained bytes")
            check(try LibraryStore(url: root.appendingPathComponent("library.json")).snapshot.clips.first { $0.id == legacy.id }?.text == "first", "HTML read repair leaves on-disk legacy data intact")
        }
        // A failed pause save must not resume capture in memory; a failed start
        // must not read clipboard contents while pretending consent was saved.
        let blockedURL = root.appendingPathComponent("blocked/library.json")
        let suiteName = "SparkleCopy.Test." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let blocked = AppModel(testing: true, testLibraryURL: blockedURL, pauseDefaults: defaults)
        try wait { blocked.ready }
        blocked.preference { $0.recording = true; $0.recordingSound = false }
        try wait { blocked.state.preferences.recording }
        try FileManager.default.moveItem(at: blockedURL, to: root.appendingPathComponent("preserved-blocked.json"))
        try FileManager.default.createDirectory(at: blockedURL, withIntermediateDirectories: false)
        blocked.setRecording(false, pasteboard: pb)
        try wait { blocked.message != nil }
        check(!blocked.isRecording && blocked.state.preferences.recording, "Pause remains effective when saving preferences fails")
        let before = blocked.state.clips.count
        blocked.message = nil; blocked.setRecording(true, pasteboard: pb)
        try wait { blocked.message != nil }
        check(!blocked.isRecording && blocked.state.clips.count == before, "Failed start remains paused and never ingests content")
        try FileManager.default.removeItem(at: blockedURL)
        try FileManager.default.moveItem(at: root.appendingPathComponent("preserved-blocked.json"), to: blockedURL)
        let reopened = AppModel(testing: true, testLibraryURL: blockedURL, pauseDefaults: defaults)
        try wait { reopened.ready }
        check(reopened.pausePending && !reopened.isRecording, "Uncommitted pause survives restarting with an old enabled library")
        reopened.setRecording(true, pasteboard: pb)
        try wait { reopened.isRecording }
        check(!reopened.pausePending && !reopened.state.clips.contains { $0.text == "new-after-resume" }, "Explicit start clears pending pause without reading existing content")
        let other = try LibraryStore(url: blockedURL)
        let layout = !other.snapshot.preferences.horizontal
        try other.transaction { $0.preferences.horizontal = layout }
        reopened.setRecording(false, pasteboard: pb)
        try wait { !reopened.state.preferences.recording }
        let persisted = try LibraryStore(url: blockedURL).snapshot.preferences
        check(!persisted.recording && persisted.horizontal == layout, "Pause safely rebases a concurrent edit")
        let held = root.appendingPathComponent("retry-backup.json")
        reopened.setRecording(true, pasteboard: pb)
        try wait { reopened.isRecording }
        try FileManager.default.moveItem(at: blockedURL, to: held)
        pb.clearContents(); pb.setString("retry-once", forType: .string)
        reopened.poll(pasteboard: pb)
        try wait { reopened.unsavedCapture }
        try FileManager.default.moveItem(at: held, to: blockedURL)
        try wait { reopened.state.clips.contains { $0.text == "retry-once" } }
        check(!reopened.unsavedCapture && reopened.message == nil, "Transient failure recovers without duplicates or a stale error")
        try FileManager.default.moveItem(at: blockedURL, to: held)
        pb.clearContents(); pb.setString("retry-cancel", forType: .string)
        reopened.poll(pasteboard: pb)
        try wait { reopened.unsavedCapture }
        try FileManager.default.moveItem(at: held, to: blockedURL)
        reopened.setRecording(false, pasteboard: pb)
        try wait { !reopened.state.preferences.recording }
        reopened.setRecording(true, pasteboard: pb)
        try wait { reopened.isRecording }
        RunLoop.main.run(until: Date().addingTimeInterval(0.55))
        reopened.flush()
        check(try !LibraryStore(url: blockedURL).snapshot.clips.contains { $0.text == "retry-cancel" }, "Retries cannot cross pause and resume")
        guard failures.isEmpty else {
            throw NSError(domain: "SparkleCopyBoundary", code: 1, userInfo: [NSLocalizedDescriptionKey: failures.joined(separator: "; ")])
        }
        print("INDEPENDENT BOUNDARY CHECKS PASSED")
    }
}


extension AuditChecks {
    @MainActor static func groupManagementChecks() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("SparkleCopy-Groups-\(UUID())/library.json")
        let model = AppModel(testing: true, testLibraryURL: url)
        func wait(_ condition: () -> Bool) throws {
            let deadline = Date().addingTimeInterval(8)
            while !condition(), Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.005)) }
            guard condition() else { throw LibraryError.missing }
        }
        func check(_ condition: Bool) throws { if !condition { throw LibraryError.corrupt } }
        try wait { model.ready }
        for scope in [GroupScope.phrases, .favorites] {
            for name in ["Z", "A", "Empty"] {
                var saved: Bool?
                model.createGroup(name, scope: scope) { saved = $0 }
                try wait { saved != nil }; try check(saved == true)
            }
            model.reorderGroup("Empty", relativeTo: "Z", after: false, scope: scope)
            try wait { let order = model.state.groups(scope); return order.firstIndex(of: "Empty")! + 1 == order.firstIndex(of: "Z")! }
            let ids = Set(model.state.clips.filter { scope == .phrases ? $0.isPhrase : $0.favorite }.map(\.id))
            var saved: Bool?
            model.move(ids, to: "Z", scope: scope) { saved = $0 }
            try wait { saved != nil }; try check(saved == true)
            var observedBeforePublish = false
            let subscriber = model.groupRenamed.sink { change in
                if change.scope == scope && change.old == "Z" && change.name == "Renamed" {
                    observedBeforePublish = model.state.groups(scope).contains("Z")
                }
            }
            saved = nil
            model.renameGroup("Z", to: "Renamed", scope: scope) { saved = $0 }
            try wait { saved != nil }
            try check(saved == true && observedBeforePublish)
            try check(model.state.groupCount("Renamed", scope: scope) == ids.count)
            try check(try LibraryStore(url: url).snapshot.groups(scope) == model.state.groups(scope))
            subscriber.cancel()
            // Missing destinations fail atomically and leave both UI and disk unchanged.
            saved = nil
            model.move(ids, to: "Missing", scope: scope) { saved = $0 }
            try wait { saved != nil }; try check(saved == false)
            try check(model.state.groupCount("Renamed", scope: scope) == ids.count)
            model.message = nil
        }
        let ids = Set(model.state.clips.filter(\.isPhrase).map(\.id))
        var saved: Bool?
        model.remove(ids, scope: .phrases) { saved = $0 }
        try wait { saved != nil }; try check(saved == true)
        try check(model.state.clips.allSatisfy { !ids.contains($0.id) })
        try check(try LibraryStore(url: url).snapshot.clips.map(\.id) == model.state.clips.map(\.id))
        print("GROUP MANAGEMENT MODEL CHECKS PASSED")
    }
}

extension AuditChecks {
    /// Exercises the actual storage queue and pasteboard capture without
    /// terminating the test process or touching the general clipboard.
    @MainActor static func responsivenessChecks() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("SparkleCopy-Responsive-\(UUID())")
        let url = folder.appendingPathComponent("library.json")
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally(); try? FileManager.default.removeItem(at: folder) }
        func require(_ success: Bool, _ detail: String) throws {
            guard success else { throw NSError(domain: "ResponsiveAudit", code: 1, userInfo: [NSLocalizedDescriptionKey: detail]) }
        }
        func wait(_ description: String, _ test: () -> Bool) throws {
            let limit = Date().addingTimeInterval(12)
            while !test() && Date() < limit { RunLoop.main.run(until: Date().addingTimeInterval(0.005)) }
            try require(test(), description)
        }
        let seed = try LibraryStore(url: url)
        try seed.transaction { $0.preferences.recordingSound = false }
        let model = AppModel(testing: true, testLibraryURL: url)
        try wait("Open isolated library") { model.ready }
        board.setString("before start", forType: .string)
        model.setRecording(true, pasteboard: board)
        try wait("Start recording") { model.isRecording }
        try require(model.state.clips.isEmpty, "Starting recording skipped earlier text")
        let full = ProcessInfo.processInfo.environment["SPARKLECOPY_STRESS"] == "1"
        let size = full ? 3072 : 1024
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8,
                                      samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                      bytesPerRow: 0, bitsPerPixel: 0)!
        memset(bitmap.bitmapData!, 232, bitmap.bytesPerRow * size)
        let data = bitmap.tiffRepresentation!
        board.clearContents(); board.setData(data, forType: .tiff)
        let start = Date()
        model.poll(pasteboard: board)
        let foreground = -start.timeIntervalSinceNow
        board.clearContents(); board.setString("after image", forType: .string)
        model.poll(pasteboard: board)
        try wait("Collect TIFF and following text") { model.state.clips.count == 2 }
        let image = model.state.clips[1]
        try require(model.state.clips.first?.text == "after image" && image.items[0][0].type == "public.png", "Conversion preserves capture order")
        var thumbnail: ClipImagePreview?
        var cacheHit = false
        Task {
            thumbnail = await model.loadThumbnail(for: image)
            // NSCache may evict at any time, particularly between run-loop turns.
            cacheHit = thumbnail === model.cachedPreview(for: image)
        }
        try wait("Background thumbnail") { thumbnail != nil }
        try require(thumbnail?.thumbnail.size == NSSize(width: 600, height: 600), "Background thumbnail dimensions")
        try require(cacheHit, "Thumbnail is shared immediately after decoding")
        print("TIFF_CAPTURE pixels=\(size) main_ms=\(foreground * 1000) with_thumbnail_ms=\(-start.timeIntervalSinceNow * 1000)")

        func lock() throws -> Int32 {
            let fd = Darwin.open(url.appendingPathExtension("lock").path, O_WRONLY)
            guard fd >= 0, flock(fd, LOCK_EX) == 0 else { throw LibraryError.missing }
            return fd
        }
        let held = try lock()
        board.clearContents(); board.setString("discard during lock", forType: .string)
        model.poll(pasteboard: board)
        model.setRecording(false, pasteboard: board)
        Darwin.close(held)
        try wait("Drain pause") { !model.state.preferences.recording }
        try require(model.state.clips.count == 2, "Pause cancels a queued capture")
        model.clearClipboardHistory()
        try wait("Clear image data") { model.state.clips.isEmpty }
        try require(model.cachedPreview(for: image) == nil, "Clearing history discards thumbnails")
        var regenerated: ClipImagePreview?
        Task { regenerated = await model.loadThumbnail(for: image) }
        try wait("Rebuild evicted thumbnail") { regenerated != nil }
        try require(regenerated !== thumbnail && regenerated?.pixelSize == thumbnail?.pixelSize,
                    "Evicted preview is rebuilt from a retained fixture with original dimensions")
        for seconds in full ? [0.75, 5.0] : [0.12, 0.2] {
            let descriptor = try lock()
            DispatchQueue.global().asyncAfter(deadline: .now() + seconds) { Darwin.close(descriptor) }
            let previous = model.state.preferences.horizontal
            model.preference { $0.horizontal.toggle() }
            var reply: Bool?
            let began = Date()
            try require(model.waitForWrites { reply = $0 }, "Defer quit with pending writes")
            let elapsed = -began.timeIntervalSinceNow
            var pulse = false
            DispatchQueue.main.async { pulse = true }
            try wait("Main loop progresses during lock") { pulse }
            try require(reply == nil && model.waitingToQuit, "Quit is asynchronous")
            if seconds > 0.15 && seconds != 0.75 {
                model.cancelQuit()
                try require(reply == false && !model.waitingToQuit, "Cancel exit without dropping edits")
            }
            try wait("Saved preference before exit") { reply != nil && model.state.preferences.horizontal != previous }
            let disk = try LibraryStore(url: url)
            try require(disk.snapshot.preferences.horizontal != previous, "Preference on disk")
            print("QUIT_DRAIN lock_s=\(seconds) main_ms=\(elapsed * 1000) completion=\(reply == true)")
        }
        // A terminateLater call can enter a modal run loop from a block already
        // executing on DispatchQueue.main. A second main-queue block cannot run
        // there. Exercise that ordering without ever quitting the developer's app.
        var modalAnswer: Bool?
        DispatchQueue.main.async {
            model.preference { $0.horizontal.toggle() }
            var saved = false
            let deferred = model.waitForWrites { saved = $0 }
            let limit = Date().addingTimeInterval(3)
            while !saved, Date() < limit {
                _ = RunLoop.main.run(mode: .modalPanel, before: Date().addingTimeInterval(0.01))
            }
            modalAnswer = deferred && saved
        }
        try wait("Modal quit run loop") { modalAnswer != nil }
        try require(modalAnswer == true, "Quit receives completion inside the modal loop")

        var sample = LibrarySnapshot()
        let body = String(repeating: "ABcd 1234 ", count: full ? 4200 : 30)
        sample.clips = (0..<(full ? 500 : 200)).map { index in
            Clip(kind: .text, title: "Demo \(index)", text: body, source: "Sample",
                 items: [[Representation("public.utf8-plain-text", Data(body.utf8))]])
        }
        let query = LibraryFilter(revision: 1, page: .history, kind: nil, group: nil, query: "Demo absent")
        let latest = LibraryFilter(revision: 2, page: .history, kind: .text, group: nil, query: "Demo 1234")
        var done = false
        let work = Task { _ = await query.backgroundResults(in: sample); done = Task.isCancelled }
        work.cancel()
        try wait("Cancel search") { done }
        var matched: [Clip]?
        let began = Date()
        Task { matched = await latest.backgroundResults(in: sample) }
        try wait("Finish latest search") { matched != nil }
        try require(matched?.count == sample.clips.count, "Unicode-aware multi-keyword search across fields")
        print("BACKGROUND_SEARCH rows=\(sample.clips.count) elapsed_ms=\(-began.timeIntervalSinceNow * 1000)")
        if full {
            var misses: [Clip]?
            var intervals: [Double] = []
            let start = Date()
            Task { misses = await query.backgroundResults(in: sample) }
            while misses == nil, -start.timeIntervalSinceNow < 8 {
                let tick = Date()
                RunLoop.main.run(until: tick.addingTimeInterval(0.005))
                intervals.append(-tick.timeIntervalSinceNow * 1000)
            }
            try require(misses?.isEmpty == true && !intervals.isEmpty, "Large no-match query completed")
            print("SEARCH_MISS elapsed_ms=\(-start.timeIntervalSinceNow * 1000) loop_p95_ms=\(intervals.sorted()[Int(Double(intervals.count - 1) * 0.95)]) ticks=\(intervals.count)")
        }
        print("RESPONSIVENESS CHECKS PASSED")
    }
}
