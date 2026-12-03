import XCTest
@testable import CopyCore

final class LibraryTests: XCTestCase {
    func testClearHistoryPreservesProtectedPayloadsGroupsPreferencesAndOriginalFiles() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("SparkleCopy-clear-\(UUID())/library.json")
        let originalFile = FileManager.default.temporaryDirectory.appendingPathComponent("SparkleCopy-clear-original-\(UUID()).txt")
        let originalBytes = Data("original file must remain".utf8); try originalBytes.write(to: originalFile)
        let store = try LibraryStore(url: url)
        var favorite = clip("saved favorite"); favorite.favorite = true; favorite.favoriteGroup = "收藏组"
        favorite.bookmarks = [Data([1, 2, 3])]
        var phrase = clip("saved snippet"); phrase.isPhrase = true; phrase.group = "用语组"
        var both = clip("saved in both"); both.favorite = true; both.isPhrase = true
        let protected = [favorite, phrase, both]
        let ordinaryFile = Clip(kind: .file, title: "file reference", text: originalFile.path, source: "Test", items: [[Representation("public.file-url", Data(originalFile.absoluteString.utf8))]])
        try store.transaction { state in
            state.clips = [self.clip("ordinary text"), favorite, ordinaryFile, phrase, both]
            state.phraseGroups = ["用语组", "空用语组"]; state.favoriteGroups = ["收藏组", "空收藏组"]
            state.preferences.recording = true; state.preferences.shortcut = "doubleOption"
        }
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        let preferences = try encoder.encode(store.snapshot.preferences)
        try store.clearClipboardHistory()
        let reloaded = try LibraryStore(url: url)
        XCTAssertEqual(try encoder.encode(reloaded.snapshot.clips), try encoder.encode(protected))
        XCTAssertEqual(Set(reloaded.snapshot.phraseGroups), Set(["用语组", "空用语组"]))
        XCTAssertEqual(Set(reloaded.snapshot.favoriteGroups), Set(["收藏组", "空收藏组"]))
        XCTAssertEqual(try encoder.encode(reloaded.snapshot.preferences), preferences)
        XCTAssertEqual(try Data(contentsOf: originalFile), originalBytes)
        try store.clearClipboardHistory()
        XCTAssertEqual(try encoder.encode(store.snapshot.clips), try encoder.encode(protected))
    }
    func store() throws -> LibraryStore {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("SparkleCopyTests-\(UUID())")
        return try LibraryStore(url: folder.appendingPathComponent("library.json"))
    }
    func clip(_ text: String, now: Date = Date()) -> Clip {
        Clip(kind: .text, title: text, text: text, source: "Test", items: [[Representation("public.utf8-plain-text", Data(text.utf8))]], now: now)
    }
    func testRecordingSoundDefaultsAndPersistencePreserveOtherPreferences() throws {
        let legacy = Data(#"{"recording":true,"shortcut":"doubleCommand","language":"zh-Hant"}"#.utf8)
        let preferences = try JSONDecoder().decode(Preferences.self, from: legacy)
        XCTAssertTrue(Preferences().recordingSound)
        XCTAssertTrue(preferences.recordingSound)
        XCTAssertTrue(preferences.recording)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("SparkleCopy-sound-\(UUID())/library.json")
        let store = try LibraryStore(url: url)
        try store.transaction { $0.preferences = preferences; $0.preferences.recordingSound = true }
        let reloaded = try LibraryStore(url: url)
        XCTAssertTrue(reloaded.snapshot.preferences.recordingSound)
        XCTAssertEqual(reloaded.snapshot.preferences.shortcut, "doubleCommand")
        XCTAssertEqual(reloaded.snapshot.preferences.language, "zh-Hant")
        XCTAssertTrue(reloaded.snapshot.preferences.recording)
        try reloaded.transaction { $0.preferences.recordingSound = false }
        XCTAssertFalse(try LibraryStore(url: url).snapshot.preferences.recordingSound)
    }
    func testPersistenceRoundTrip() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("SparkleCopyTests-\(UUID())/library.json")
        let first = try LibraryStore(url: url)
        let item = clip("你好 👋\nline 2")
        try first.ingest(item)
        let reloaded = try LibraryStore(url: url)
        XCTAssertEqual(reloaded.snapshot.clips.first?.text, item.text)
        XCTAssertEqual(reloaded.snapshot.clips.first?.items.first?.first?.data, Data(item.text.utf8))
    }
    func testDedupPreservesFavoriteAndIdentity() throws {
        let store = try store(); let item = clip("same")
        try store.ingest(item)
        try store.transaction { $0.clips[0].favorite = true }
        try store.ingest(clip("same"), now: Date().addingTimeInterval(100))
        XCTAssertEqual(store.snapshot.clips.count, 1)
        XCTAssertEqual(store.snapshot.clips[0].id, item.id)
        XCTAssertTrue(store.snapshot.clips[0].favorite)
    }
    func testHistoryLimitProtectsFavoriteAndPhrase() throws {
        let store = try store(); var saved = clip("saved"); saved.favorite = true
        var phrase = clip("phrase"); phrase.isPhrase = true
        try store.transaction { $0.preferences.maxHistory = 1; $0.clips = [saved, phrase] }
        try store.ingest(clip("old", now: Date().addingTimeInterval(-1000)))
        try store.ingest(clip("new"))
        XCTAssertEqual(Set(store.snapshot.clips.map(\.text)), Set(["saved", "phrase", "new"]))
    }
    func testRetentionUsesLastCopyAndProtectsSavedContent() throws {
        let store = try store(); let now = Date(); let past = now.addingTimeInterval(-60 * 86400)
        var saved = clip("saved", now: past); saved.favorite = true
        try store.transaction { $0.clips = [self.clip("expired", now: past), saved] }
        try store.ingest(clip("current", now: now), now: now)
        XCTAssertEqual(Set(store.snapshot.clips.map(\.text)), Set(["saved", "current"]))
    }
    func testDeletingRecordDoesNotDeleteOtherRecords() throws {
        let store = try store(); let first = clip("first"), second = clip("second")
        try store.ingest(first); try store.ingest(second); try store.remove(first.id)
        XCTAssertEqual(store.snapshot.clips.map(\.id), [second.id])
    }
    func testCorruptionNeverOverwritesSource() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("SparkleCopy-corrupt-\(UUID()).json")
        let bytes = Data("{broken".utf8); try bytes.write(to: url)
        XCTAssertThrowsError(try LibraryStore(url: url)); XCTAssertEqual(try Data(contentsOf: url), bytes)
    }
    func testFutureSchemaNeverOverwritesSource() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("SparkleCopy-future-\(UUID()).json")
        var state = LibrarySnapshot(); state.version = 9
        let bytes = try JSONEncoder().encode(state); try bytes.write(to: url)
        XCTAssertThrowsError(try LibraryStore(url: url)); XCTAssertEqual(try Data(contentsOf: url), bytes)
    }
    func testWriteFailureDoesNotPublishMutation() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("SparkleCopy-fail-\(UUID())")
        let store = try LibraryStore(url: root.appendingPathComponent("library.json"))
        try Data("blocking file".utf8).write(to: root)
        XCTAssertThrowsError(try store.ingest(clip("must not publish")))
        XCTAssertTrue(store.snapshot.clips.isEmpty)
    }
    func testPerItemSizeLimitDoesNotChangeData() throws {
        let store = try store()
        let tooBig = Clip(kind: .image, title: "test", text: "", source: "Test", items: [[Representation("public.png", Data(repeating: 1, count: LibraryStore.itemLimit + 1))]])
        XCTAssertThrowsError(try store.ingest(tooBig)); XCTAssertTrue(store.snapshot.clips.isEmpty)
    }
    func testSensitiveClipboardMarkers() {
        for marker in ClipboardPrivacy.ignoredTypes { XCTAssertTrue(ClipboardPrivacy.shouldIgnore(["public.utf8-plain-text", marker])) }
        XCTAssertFalse(ClipboardPrivacy.shouldIgnore(["public.utf8-plain-text", "public.png"]))
    }
    func testMultipleSearchTermsAndUnicode() {
        var item = clip("你好 Sparkle macOS"); item.group = "工作"
        XCTAssertTrue(item.matches("你好 macos")); XCTAssertTrue(item.matches("sparkle 工作"))
        XCTAssertTrue(item.matches("  \n")); XCTAssertFalse(item.matches("你好 missing"))
    }
    func testFingerprintIncludesTypeAndItemBoundaries() {
        let a = Clip(kind: .text, title: "", text: "", source: "", items: [[Representation("a", Data("bc".utf8))]])
        let b = Clip(kind: .text, title: "", text: "", source: "", items: [[Representation("ab", Data("c".utf8))]])
        XCTAssertNotEqual(a.fingerprint, b.fingerprint)
    }
    func testPhraseIsSeparateFromSameHistoryText() throws {
        let store = try store(); var phrase = clip("hello"); phrase.isPhrase = true
        try store.transaction { $0.clips = [phrase] }; try store.ingest(clip("hello"))
        XCTAssertEqual(store.snapshot.clips.count, 2)
    }
    func testFirstLaunchDoesNotRecordWithoutConsent() throws {
        let store = try store(); XCTAssertFalse(store.snapshot.preferences.recording)
        XCTAssertEqual(store.snapshot.preferences.language, "system")
    }
    func testTransactionEnforcesItemLimitForSnippets() throws {
        let store = try store()
        var item = Clip(kind: .image, title: "", text: "", source: "Test", items: [[Representation("public.png", Data(repeating: 0, count: LibraryStore.itemLimit + 1))]])
        item.isPhrase = true
        XCTAssertThrowsError(try store.transaction { $0.clips = [item] })
        XCTAssertTrue(store.snapshot.clips.isEmpty)
    }
    func testLegacySchemaRetainsRecordsAndGroupsWithoutQueueFeature() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("SparkleCopy-migration-\(UUID()).json")
        var original = LibrarySnapshot(); var saved = clip("legacy"); saved.isPhrase = true; saved.group = "工作"; saved.favorite = true
        original.clips = [saved]
        var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(original)) as! [String: Any]
        json["version"] = 1; json["queue"] = [saved.id.uuidString]
        json.removeValue(forKey: "phraseGroups"); json.removeValue(forKey: "favoriteGroups")
        var records = json["clips"] as! [[String: Any]]; records[0].removeValue(forKey: "favoriteGroup"); json["clips"] = records
        var prefs = json["preferences"] as! [String: Any]; prefs.removeValue(forKey: "showMenuBar"); prefs["appearance"] = "dark"; json["preferences"] = prefs
        let bytes = try JSONSerialization.data(withJSONObject: json); try bytes.write(to: url)
        let store = try LibraryStore(url: url)
        XCTAssertEqual(try Data(contentsOf: url), bytes)
        XCTAssertEqual(store.snapshot.clips[0].id, saved.id); XCTAssertEqual(store.snapshot.clips[0].text, saved.text)
        XCTAssertTrue(store.snapshot.preferences.showMenuBar); XCTAssertEqual(store.snapshot.phraseGroups, ["工作"])
        try store.transaction { $0.preferences.maxHistory = 100 }
        let persisted = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any]
        XCTAssertNil(persisted["queue"]); XCTAssertEqual(persisted["version"] as? Int, 3)
    }
    func testIndependentGroupsAndEmptyGroupPersistence() throws {
        let store = try store()
        try store.transaction { try $0.createGroup("工作", scope: .phrases); try $0.createGroup("工作", scope: .favorites) }
        XCTAssertEqual(store.snapshot.phraseGroups, ["工作"]); XCTAssertEqual(store.snapshot.favoriteGroups, ["工作"])
        XCTAssertThrowsError(try store.transaction { try $0.createGroup(" 工作 ", scope: .phrases) })
        XCTAssertThrowsError(try store.transaction { try $0.createGroup("  ", scope: .phrases) })
    }
    func testMoveAndDeleteGroupRetainContentAndOtherScope() throws {
        var state = LibrarySnapshot(); var record = clip("retain all payload"); record.isPhrase = true; record.favorite = true
        state.clips = [record]; try state.createGroup("用语组", scope: .phrases); try state.createGroup("收藏组", scope: .favorites)
        try state.move(record.id, to: "用语组", scope: .phrases); try state.move(record.id, to: "收藏组", scope: .favorites)
        state.deleteGroup("用语组", scope: .phrases)
        XCTAssertEqual(state.clips.count, 1); XCTAssertEqual(state.clips[0].group, ""); XCTAssertEqual(state.clips[0].favoriteGroup, "收藏组")
        XCTAssertEqual(state.clips[0].items, record.items); XCTAssertTrue(state.clips[0].favorite)
        state.deleteGroup("收藏组", scope: .favorites)
        XCTAssertEqual(state.clips[0].favoriteGroup, ""); XCTAssertTrue(state.clips[0].isPhrase)
    }
    func testPlainTransformsUnicodeAndLineEndings() {
        let input = "A B\tC\r\nD\u{2028}E\u{3000}F\u{00a0}G"
        XCTAssertEqual(CopyMode.withoutNewlines.transform(input), "A B\tCDE\u{3000}F\u{00a0}G")
        XCTAssertEqual(CopyMode.withoutSpaces.transform(input), "ABC\r\nD\u{2028}EFG")
        XCTAssertEqual(CopyMode.plainText.transform(input), input)
    }
    func testDeletedFavoriteGroupDoesNotReturnWhenRefavoriting() throws {
        var state = LibrarySnapshot(); var record = clip("temporarily unfavorited")
        record.favoriteGroup = "旧组"; state.clips = [record]
        try state.createGroup("旧组", scope: .favorites)
        state.deleteGroup("旧组", scope: .favorites)
        state.clips[0].favorite = true
        let reloaded = try JSONDecoder().decode(LibrarySnapshot.self, from: JSONEncoder().encode(state))
        XCTAssertTrue(reloaded.favoriteGroups.isEmpty)
        XCTAssertEqual(reloaded.clips[0].favoriteGroup, "")
        XCTAssertEqual(reloaded.clips[0].items, record.items)
    }
    func testDoubleModifierStandaloneSequence() {
        var detector = ModifierDoubleTap()
        XCTAssertFalse(detector.update(pressed: true, otherModifiers: false, time: 1))
        XCTAssertFalse(detector.update(pressed: false, otherModifiers: false, time: 1.08))
        XCTAssertFalse(detector.update(pressed: true, otherModifiers: false, time: 1.2))
        XCTAssertTrue(detector.update(pressed: false, otherModifiers: false, time: 1.28))
        XCTAssertFalse(detector.update(pressed: false, otherModifiers: false, time: 1.3))
    }
    func testDoubleModifierRejectsHoldChordAndSlowTap() {
        var detector = ModifierDoubleTap()
        _ = detector.update(pressed: true, otherModifiers: false, time: 1)
        XCTAssertFalse(detector.update(pressed: false, otherModifiers: false, time: 2))
        _ = detector.update(pressed: true, otherModifiers: false, time: 2.1)
        _ = detector.update(pressed: true, otherModifiers: true, time: 2.15)
        XCTAssertFalse(detector.update(pressed: false, otherModifiers: false, time: 2.2))
        _ = detector.update(pressed: true, otherModifiers: false, time: 3)
        _ = detector.update(pressed: false, otherModifiers: false, time: 3.1)
        _ = detector.update(pressed: true, otherModifiers: false, time: 4)
        XCTAssertFalse(detector.update(pressed: false, otherModifiers: false, time: 4.1))
        detector.reset()
    }
}
