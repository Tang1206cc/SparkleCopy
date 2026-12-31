import XCTest
@testable import CopyCore

final class AuditRegressionTests: XCTestCase {
    func testUnreadableLocationIsNotAnEmptyLibrary() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try Data("not a folder".utf8).write(to: root)
        defer { try? FileManager.default.removeItem(at: root) }
        XCTAssertThrowsError(try LibraryStore(url: root.appendingPathComponent("library.json")))
        XCTAssertEqual(try Data(contentsOf: root), Data("not a folder".utf8))
    }

    func testRolling200ContinuesRecordingAndKeepsProtectedContent() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("SparkleCopy-rolling-\(UUID())/library.json")
        let store = try LibraryStore(url: url)
        let start = Date()
        var favorite = clip("favorite stays"); favorite.favorite = true
        var phrase = clip("phrase stays"); phrase.isPhrase = true
        let original = (0..<200).map { i -> Clip in
            var item = clip("history \(i)"); item.lastUsed = start.addingTimeInterval(Double(i)); return item
        }
        try store.transaction { $0.clips = original + [favorite, phrase]; $0.preferences.maxHistory = 200 }
        for i in 200..<210 {
            var incoming = clip("history \(i)"); incoming.lastUsed = start.addingTimeInterval(Double(i))
            try store.ingest(incoming, now: incoming.lastUsed)
            let ordinary = store.snapshot.clips.filter { !$0.isPhrase && !$0.favorite }.sorted { $0.lastUsed > $1.lastUsed }
            XCTAssertEqual(ordinary.count, 200)
            XCTAssertEqual(ordinary.first?.text, incoming.text)
            XCTAssertEqual(ordinary.last?.text, "history \(i - 199)")
            XCTAssertTrue(store.snapshot.clips.contains { $0.id == favorite.id })
            XCTAssertTrue(store.snapshot.clips.contains { $0.id == phrase.id })
        }
        let duplicate = store.snapshot.clips.first { $0.text == "history 50" }!
        try store.ingest(clip("history 50"), now: start.addingTimeInterval(300))
        XCTAssertEqual(store.snapshot.clips.count, 202)
        XCTAssertEqual(store.snapshot.clips.filter { !$0.isPhrase && !$0.favorite }.max(by: { $0.lastUsed < $1.lastUsed })?.id, duplicate.id)
        XCTAssertEqual(try LibraryStore(url: url).snapshot.clips.count, 202)
    }
    func testEmptySearchAndCrossFieldTermsPreserveSearchBehavior() {
        var item = clip(String(repeating: "正文🙂", count: 10_000))
        item.title = "Café"; item.source = "Safari"; item.group = "工作"
        XCTAssertTrue(item.matches("")); XCTAssertTrue(item.matches(" \n\t"))
        XCTAssertTrue(item.matches("cafe Safari 工作"))
        XCTAssertFalse(item.matches("Safari missing"))
    }
    func testStaleWriterCannotOverwriteAnotherInstancesSavedData() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("SparkleCopy-writers-\(UUID())/library.json")
        let first = try LibraryStore(url: url)
        try first.ingest(clip("original"))
        let second = try LibraryStore(url: url)
        try first.ingest(clip("newer saved content"))
        let latest = try Data(contentsOf: url)
        XCTAssertThrowsError(try second.ingest(clip("stale writer")))
        XCTAssertEqual(try Data(contentsOf: url), latest)
        XCTAssertEqual(second.snapshot.clips.map(\.text), ["original"])
        let reopened = try LibraryStore(url: url)
        try reopened.ingest(clip("after reopen"))
        XCTAssertEqual(Set(reopened.snapshot.clips.map(\.text)), ["original", "newer saved content", "after reopen"])
    }
    func testInPlaceExternalEditAfterOpeningLibraryIsPreserved() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appendingPathComponent("library.json")
        let writer = try LibraryStore(url: url)
        var record = clip(String(repeating: "a", count: 400_000))
        record.title = "Original title"
        try writer.ingest(record)
        let stale = try LibraryStore(url: url)
        let data = try Data(contentsOf: url)
        let title = try XCTUnwrap(data.range(of: Data("Original title".utf8)))
        let handle = try FileHandle(forWritingTo: url)
        try handle.seek(toOffset: UInt64(title.lowerBound))
        try handle.write(contentsOf: Data("External title".utf8))
        try handle.close()
        XCTAssertThrowsError(try stale.clearClipboardHistory())
        XCTAssertEqual(try LibraryStore(url: url).snapshot.clips.first?.title, "External title")
    }

    func testTwoInitiallyEmptyStoresDoNotOverwriteFirstSave() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("SparkleCopy-first-save-\(UUID())/library.json")
        let first = try LibraryStore(url: url), second = try LibraryStore(url: url)
        try first.ingest(clip("first save"))
        let latest = try Data(contentsOf: url)
        XCTAssertThrowsError(try second.ingest(clip("second save")))
        XCTAssertEqual(try Data(contentsOf: url), latest)
    }
    func testRemovedOrExternallyReplacedLibraryIsNotRecreatedByStaleState() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("SparkleCopy-replaced-\(UUID())/library.json")
        let store = try LibraryStore(url: url)
        try store.ingest(clip("old state"))
        let preserved = url.deletingLastPathComponent().appendingPathComponent("preserved.json")
        try FileManager.default.moveItem(at: url, to: preserved)
        XCTAssertThrowsError(try store.ingest(clip("must not resurrect")))
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
        let replacement = Data("unrecognized external file".utf8)
        try replacement.write(to: url)
        XCTAssertThrowsError(try store.clearClipboardHistory())
        XCTAssertEqual(try Data(contentsOf: url), replacement)
    }
    func clip(_ value: String) -> Clip {
        Clip(kind: .text, title: value, text: value, source: "Audit", items: [[Representation("public.utf8-plain-text", Data(value.utf8))]])
    }
    func testCapacityFailureKeepsPreviousBytesAndState() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("SparkleCopy-capacity-\(UUID())/library.json")
        let store = try LibraryStore(url: url)
        let original = clip("must survive"); try store.ingest(original)
        let before = try Data(contentsOf: url)
        let payload = Data(repeating: 65, count: 6 * 1024 * 1024)
        let oversizedLibrary = (0..<9).map { i in Clip(kind: .image, title: "\(i)", text: "", source: "Audit", items: [[Representation("public.png", payload)]]) }
        XCTAssertThrowsError(try store.transaction { $0.clips = oversizedLibrary }) { error in
            guard case LibraryError.capacity = error else { return XCTFail("Expected capacity, got \(error)") }
        }
        XCTAssertEqual(store.snapshot.clips.map(\.id), [original.id])
        XCTAssertEqual(try Data(contentsOf: url), before)
    }
    func testDuplicateIDsAreRejectedWithoutOverwritingData() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("SparkleCopy-duplicate-\(UUID()).json")
        var state = LibrarySnapshot(); let item = clip("duplicate"); state.clips = [item, item]
        let bytes = try JSONEncoder().encode(state); try bytes.write(to: url)
        XCTAssertThrowsError(try LibraryStore(url: url))
        XCTAssertEqual(try Data(contentsOf: url), bytes)
    }
    func testManyRecordsKeepNewestAndProtectedRecordsAfterReload() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("SparkleCopy-volume-\(UUID())/library.json")
        let store = try LibraryStore(url: url); let now = Date()
        var favorite = clip("favorite"); favorite.favorite = true
        var phrase = clip("phrase"); phrase.isPhrase = true
        var records = (0..<650).map { i -> Clip in
            var c = clip("record \(i)"); c.lastUsed = now.addingTimeInterval(Double(i)); return c
        }
        records += [favorite, phrase]
        try store.transaction { $0.clips = records; $0.preferences.maxHistory = 500 }
        try store.ingest(clip("latest"), now: now.addingTimeInterval(1000))
        let reload = try LibraryStore(url: url)
        XCTAssertEqual(reload.snapshot.clips.count, 502)
        XCTAssertTrue(reload.snapshot.clips.contains { $0.id == favorite.id })
        XCTAssertTrue(reload.snapshot.clips.contains { $0.id == phrase.id })
        XCTAssertFalse(reload.snapshot.clips.contains { $0.text == "record 0" })
        XCTAssertTrue(reload.snapshot.clips.contains { $0.text == "record 649" })
    }
    func testUnicodeGroupNormalizationAndMissingMovesAreAtomic() throws {
        var state = LibrarySnapshot(); var item = clip("kept"); item.isPhrase = true; state.clips = [item]
        try state.createGroup(" Cafe\u{301} ", scope: .phrases)
        XCTAssertEqual(state.phraseGroups, ["Café"])
        XCTAssertThrowsError(try state.createGroup("CAFÉ", scope: .phrases))
        XCTAssertThrowsError(try state.move(item.id, to: "missing", scope: .phrases))
        XCTAssertEqual(state.clips[0].group, "")
        XCTAssertThrowsError(try state.move(UUID(), to: "Café", scope: .phrases))
        XCTAssertEqual(state.clips[0].items, item.items)
    }
    func testLocalFilePermissionsArePrivate() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("SparkleCopy-permissions-\(UUID())/library.json")
        let store = try LibraryStore(url: url); try store.ingest(clip("private"))
        let file = try FileManager.default.attributesOfItem(atPath: url.path)
        let directory = try FileManager.default.attributesOfItem(atPath: url.deletingLastPathComponent().path)
        XCTAssertEqual((file[.posixPermissions] as? NSNumber)?.intValue, 0o600)
        XCTAssertEqual((directory[.posixPermissions] as? NSNumber)?.intValue, 0o700)
    }
    func testFreshFileCaptureRenewsBookmarksWithoutChangingFavoriteMetadata() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("SparkleCopy-bookmark-refresh-\(UUID())/library.json")
        let store = try LibraryStore(url: url)
        let items = [[Representation("public.file-url", Data("file:///tmp/audit-reference.txt".utf8))]]
        var old = Clip(kind: .file, title: "Saved title", text: "/tmp/audit-reference.txt", source: "Finder", items: items, bookmarks: [Data([1])])
        old.favorite = true; old.favoriteGroup = "Saved"
        try store.transaction { $0.clips = [old]; $0.favoriteGroups = ["Saved"] }
        let fresh = Clip(kind: .file, title: "New capture", text: old.text, source: "Audit", items: items, bookmarks: [Data([2])])
        try store.ingest(fresh)
        let reloaded = try LibraryStore(url: url).snapshot.clips[0]
        XCTAssertEqual(reloaded.bookmarks, fresh.bookmarks)
        XCTAssertEqual(reloaded.id, old.id); XCTAssertTrue(reloaded.favorite)
        XCTAssertEqual(reloaded.favoriteGroup, "Saved"); XCTAssertEqual(reloaded.title, old.title)
    }
    func testIncompleteFileGrantDoesNotReplaceCompleteSavedBookmarks() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("SparkleCopy-bookmark-partial-\(UUID())/library.json")
        let store = try LibraryStore(url: url)
        let items = ["a", "b"].map { [Representation("public.file-url", Data("file:///tmp/\($0).txt".utf8))] }
        let old = Clip(kind: .file, title: "Files", text: "", source: "Audit", items: items, bookmarks: [Data([1]), Data([2])])
        try store.ingest(old)
        let partial = Clip(kind: .file, title: "Files", text: "", source: "Audit", items: items, bookmarks: [Data([3])])
        try store.ingest(partial)
        XCTAssertEqual(store.snapshot.clips[0].bookmarks, old.bookmarks)
    }
    func testExtremeRetentionValueDoesNotOverflowIntegerArithmetic() {
        var state = LibrarySnapshot(); state.preferences.retentionDays = .max
        state.clips = [clip("retained")]
        LibraryStore.trim(&state, now: Date())
        XCTAssertEqual(state.clips.count, 1)
    }
    func testNoTimeLimitAndRepeatedCopyPreserveProtectedMetadata() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("SparkleCopy-no-expiry-\(UUID())/library.json")
        let store = try LibraryStore(url: url); var old = clip("old"); old.lastUsed = .distantPast
        old.favorite = true; old.favoriteGroup = "Keep"
        try store.transaction { $0.preferences.retentionDays = 0; $0.clips = [old]; $0.favoriteGroups = ["Keep"] }
        try store.ingest(clip("old"))
        XCTAssertEqual(store.snapshot.clips.count, 1)
        XCTAssertEqual(store.snapshot.clips[0].id, old.id)
        XCTAssertEqual(store.snapshot.clips[0].favoriteGroup, "Keep")
        XCTAssertEqual(store.snapshot.clips[0].items, old.items)
    }
}
