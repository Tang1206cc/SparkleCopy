import XCTest
@testable import CopyCore

final class OrderTransferTests: XCTestCase {
    func store() throws -> LibraryStore {
        try LibraryStore(url: FileManager.default.temporaryDirectory.appendingPathComponent("SparkleCopy-Transfer-\(UUID())/library.json"))
    }
    func clip(_ text: String, phrase: Bool = true, favorite: Bool = true, group: String = "") -> Clip {
        var result = Clip(kind: .text, title: text, text: text, source: "QA", items: [[Representation("public.utf8-plain-text", Data(text.utf8))]], now: Date(timeIntervalSinceReferenceDate: 812345678.1234567))
        result.isPhrase = phrase; result.favorite = favorite; result.group = group; return result
    }
    func encoded<T: Encodable>(_ value: T) throws -> Data {
        let encoder = JSONEncoder(); encoder.outputFormatting = .sortedKeys; return try encoder.encode(value)
    }
    func testCaptureCancelledAfterEncodingAndNoOpPreferenceKeepOriginalBytes() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("library.json")
        let store = try LibraryStore(url: url)
        try store.ingest(clip("original"))
        let bytes = try Data(contentsOf: url)
        let identity = try FileManager.default.attributesOfItem(atPath: url.path)[.systemFileNumber] as? NSNumber
        var calls = 0
        XCTAssertThrowsError(try store.ingest(clip("cancelled"), cancelled: { calls += 1; return calls > 1 })) {
            XCTAssertTrue($0 is CancellationError)
        }
        let existing = store.snapshot.preferences.horizontal
        try store.updatePreferences { $0.horizontal = existing }
        XCTAssertEqual(store.storedBytes, bytes.count)
        XCTAssertEqual(try FileManager.default.attributesOfItem(atPath: url.path)[.systemFileNumber] as? NSNumber, identity)
        XCTAssertEqual(try Data(contentsOf: url), bytes)
        XCTAssertEqual(store.snapshot.clips.map(\.text), ["original"])
    }

    func testPlainTextMustMatchEveryItemBeforeImport() throws {
        let target = try store()
        var valid = clip("one")
        valid.title = "custom"
        valid = Clip(kind: .text, title: valid.title, text: "one\ntwo", source: "QA", items: valid.items + clip("two").items)
        var state = LibrarySnapshot(); state.clips = [valid]
        var archive = LibraryArchive(snapshot: state)
        XCTAssertNoThrow(try LibraryArchive.decode(archive.encoded()))
        archive.clips[0].text = "one\nother"
        XCTAssertThrowsError(try LibraryArchive.decode(JSONEncoder().encode(archive)))
        XCTAssertThrowsError(try target.merge(archive))
        XCTAssertTrue(target.snapshot.clips.isEmpty)
        var edited = clip("é"); edited.text = "e\u{301}"
        state.clips = [edited]
        XCTAssertThrowsError(try target.merge(LibraryArchive(snapshot: state)))
    }

    func testConflictPreviewAndSeparateCopyAreIdempotentAndPreserveOrder() throws {
        let target = try store()
        let edited = clip("edited")
        try target.transaction { $0.clips = [edited] }
        var original = clip("original", group: "Group"); original.id = edited.id
        let other = clip("other")
        var input = LibrarySnapshot(); input.phraseGroups = ["Group"]
        input.clips = [original, other]; input.phraseOrder = [other.id, original.id]
        let archive = LibraryArchive(snapshot: input)
        let preview = try target.previewMerge(archive)
        XCTAssertEqual(preview.conflicts, 1); XCTAssertEqual(preview.added, 1)
        XCTAssertEqual(target.snapshot.clips.count, 1)
        XCTAssertEqual(try target.merge(archive), preview)
        let both = try target.previewMerge(archive, keepBoth: true)
        XCTAssertEqual(both.copies, 1); XCTAssertEqual(both.identical, 1)
        XCTAssertEqual(try target.merge(archive, keepBoth: true), both)
        XCTAssertEqual(try target.merge(archive, keepBoth: true).added, 0)
        XCTAssertEqual(target.snapshot.orderedClips(.phrases).map(\.text), ["edited", "other", "original"])
        XCTAssertEqual(target.snapshot.orderedClips(.phrases).last?.group, "Group")
        XCTAssertEqual(target.snapshot.orderedClips(.favorites).count, 3)
        XCTAssertEqual(target.snapshot.clips.first { $0.id == edited.id }?.text, "edited")
        XCTAssertNoThrow(try LibraryArchive(snapshot: target.snapshot).encoded())
    }

    func testRetentionForecastMatchesNextDistinctCopyAndExemptsPinned() throws {
        let now = Date()
        for days in [0, 30] {
            for maxCount in [1, 2, 200] {
                let target = try store()
                try target.transaction { $0.preferences.maxHistory = maxCount; $0.preferences.retentionDays = days }
                var input = LibrarySnapshot()
                input.clips = [clip("old", phrase: false, favorite: false), clip("current", phrase: false, favorite: false), clip("pinned", phrase: false), clip("snippet", favorite: false)]
                for i in input.clips.indices { input.clips[i].lastUsed = i == 1 ? now : now.addingTimeInterval(-40 * 86400) }
                let result = try target.merge(LibraryArchive(snapshot: input), now: now)
                XCTAssertEqual(target.snapshot.clips.count, 4)
                var fresh = clip("fresh", phrase: false, favorite: false)
                fresh.createdAt = now; fresh.lastUsed = now
                try target.ingest(fresh, now: now)
                XCTAssertEqual(target.snapshot.clips.count, 5 - result.atRisk)
                XCTAssertTrue(target.snapshot.clips.contains { $0.text == "pinned" })
                XCTAssertTrue(target.snapshot.clips.contains { $0.text == "snippet" })
            }
        }
    }

    func testExportReplacesOnlyAfterPrivateStaging() throws {
        let target = try store()
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("saved.json")
        try Data("prior".utf8).write(to: url)
        try target.ingest(clip("restored"))
        try target.exportArchive(to: url)
        XCTAssertEqual(try LibraryArchive.decode(Data(contentsOf: url)).clips.first?.text, "restored")
        XCTAssertEqual(try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int, 0o600)
        let bytes = try Data(contentsOf: url)
        try target.transaction { $0.clips[0].text = "mismatch" }
        XCTAssertThrowsError(try target.exportArchive(to: url))
        XCTAssertEqual(try Data(contentsOf: url), bytes)
    }

    func testInsertionSlotsCoverGapsFirstLastAndEveryPointerPosition() {
        let a = UUID(), b = UUID(), c = UUID(), d = UUID()
        let frames = [ReorderItemFrame(id: a, lower: 0, upper: 55), ReorderItemFrame(id: b, lower: 59, upper: 130),
                      ReorderItemFrame(id: c, lower: 134, upper: 189), ReorderItemFrame(id: d, lower: 198, upper: 253)]
        let gaps = [(-8.0, a, false, -2.0), (57, b, false, 57), (132, d, false, 132), (193.5, d, false, 193.5), (265, d, true, 255)]
        for (point, target, after, marker) in gaps {
            let result = ReorderInsertion.resolve(at: point, frames: frames.reversed(), excluding: c)
            XCTAssertEqual(result?.target, target); XCTAssertEqual(result?.after, after); XCTAssertEqual(result?.position, marker)
        }
        for dragged in [a,b,c,d] {
            for point in stride(from: -10.0, through: 270, by: 0.5) {
                let result = ReorderInsertion.resolve(at: point, frames: frames, excluding: dragged)
                XCTAssertNotNil(result); XCTAssertNotEqual(result?.target, dragged)
            }
        }
        XCTAssertNil(ReorderInsertion.resolve(at: 0, frames: [frames[0]], excluding: a))
        XCTAssertNil(ReorderInsertion.resolve(at: .nan, frames: frames, excluding: a))
    }
    func testDefaultOrderResetPreservesContentGroupsPreferencesAndOtherScope() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("SparkleCopy-Reset-\(UUID())/library.json")
        let store = try LibraryStore(url: url); let a = clip("A", group: "Work"); var b = clip("B")
        b.lastUsed = a.lastUsed.addingTimeInterval(60)
        try store.transaction { $0.clips = [a,b]; $0.phraseGroups = ["Work","Empty"]; $0.phraseOrder = [a.id,b.id]; $0.favoriteOrder = [a.id,b.id]; $0.preferences.language = "system" }
        let before = store.snapshot
        try store.transaction { $0.resetOrder(.phrases) }
        XCTAssertEqual(store.snapshot.orderedClips(.phrases).map(\.id), [b.id,a.id])
        XCTAssertEqual(store.snapshot.favoriteOrder, before.favoriteOrder)
        XCTAssertEqual(try encoded(store.snapshot.clips), try encoded(before.clips))
        XCTAssertEqual(store.snapshot.phraseGroups, before.phraseGroups)
        XCTAssertEqual(try encoded(store.snapshot.preferences), try encoded(before.preferences))
        try store.transaction { $0.resetOrder(.favorites) }
        XCTAssertEqual(store.snapshot.orderedClips(.favorites).map(\.id), [b.id,a.id])
        let reloaded = try LibraryStore(url: url)
        XCTAssertTrue(reloaded.snapshot.phraseOrder.isEmpty); XCTAssertTrue(reloaded.snapshot.favoriteOrder.isEmpty)
    }
    func testOrdersAreIndependentAndProjectThroughGroupedAndUngroupedFilters() throws {
        let store = try store(); var a = clip("A"); let b = clip("B", group: "Work"); var c = clip("C"); let d = clip("D", group: "Work")
        a.favoriteGroup = "Saved"; c.favoriteGroup = "Saved"
        try store.transaction { $0.clips = [a, b, c, d]; $0.phraseGroups = ["Work"]; $0.favoriteGroups = ["Saved"]; $0.phraseOrder = [a.id, b.id, c.id, d.id]; $0.favoriteOrder = [d.id, c.id, b.id, a.id] }
        try store.transaction { try $0.reorder(c.id, relativeTo: a.id, after: false, scope: .phrases) }
        XCTAssertEqual(store.snapshot.orderedClips(.phrases).filter { $0.group.isEmpty }.map(\.id), [c.id, a.id])
        try store.transaction { try $0.reorder(d.id, relativeTo: b.id, after: false, scope: .phrases) }
        XCTAssertEqual(store.snapshot.orderedClips(.phrases).filter { $0.group == "Work" }.map(\.id), [d.id, b.id])
        XCTAssertEqual(store.snapshot.orderedClips(.favorites).map(\.id), [d.id, c.id, b.id, a.id])
        try store.transaction { try $0.reorder(a.id, relativeTo: c.id, after: false, scope: .favorites) }
        XCTAssertEqual(store.snapshot.orderedClips(.favorites).map(\.id), [d.id, a.id, c.id, b.id])
        XCTAssertEqual(store.snapshot.orderedClips(.favorites).filter { $0.favoriteGroup == "Saved" }.map(\.id), [a.id,c.id])
        try store.transaction { try $0.reorder(b.id, relativeTo: d.id, after: false, scope: .favorites) }
        XCTAssertEqual(store.snapshot.orderedClips(.favorites).filter { $0.favoriteGroup.isEmpty }.map(\.id), [b.id,d.id])
        XCTAssertEqual(store.snapshot.orderedClips(.phrases).map(\.id), [c.id,a.id,d.id,b.id])
        XCTAssertEqual(store.snapshot.clips.map(\.group), ["", "Work", "", "Work"])
    }
    func testNewEntriesAndGroupDeletionKeepManualOrderAndContent() throws {
        let store = try store(); let a = clip("A", group: "Work"), b = clip("B", group: "Work")
        try store.transaction { $0.clips = [a,b]; $0.phraseGroups = ["Work"]; $0.phraseOrder = [b.id, a.id] }
        let c = clip("new")
        try store.transaction { $0.clips.append(c); $0.deleteGroup("Work", scope: .phrases) }
        XCTAssertEqual(store.snapshot.orderedClips(.phrases).map(\.id), [c.id,b.id,a.id])
        XCTAssertTrue(store.snapshot.clips.allSatisfy { $0.group.isEmpty })
        let before = try encoded(store.snapshot)
        XCTAssertThrowsError(try store.transaction { try $0.reorder(UUID(), relativeTo: a.id, after: false, scope: .phrases) })
        XCTAssertEqual(try encoded(store.snapshot), before)
    }
    func testOlderLibraryLoadsWithoutOrderAndSavesNewProtectedVersion() throws {
        var snapshot = LibrarySnapshot(); let a = clip("A"); snapshot.clips = [a]
        var json = try JSONSerialization.jsonObject(with: encoded(snapshot)) as! [String: Any]
        json["version"] = 2; json.removeValue(forKey: "phraseOrder"); json.removeValue(forKey: "favoriteOrder")
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("SparkleCopy-Legacy-\(UUID())")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let url = root.appendingPathComponent("library.json"); try JSONSerialization.data(withJSONObject: json).write(to: url)
        let store = try LibraryStore(url: url); XCTAssertEqual(store.snapshot.orderedClips(.phrases).map(\.id), [a.id])
        try store.transaction { $0.phraseOrder = [a.id] }
        let reloaded = try LibraryStore(url: url)
        XCTAssertEqual(reloaded.snapshot.version, 3); XCTAssertEqual(reloaded.snapshot.phraseOrder, [a.id])
    }
    func testJSONRoundTripPreservesPayloadDatesGroupsBothOrdersAndSharedIdentities() throws {
        let source = try store(); let a = clip("A", group: "Work"), b = clip("B"), history = clip("History", phrase: false, favorite: false)
        let png = Clip(kind: .image, title: "Image", text: "", source: "QA", items: [[Representation("public.png", Data([1,2,3,4]))]])
        try source.transaction { $0.clips = [a,b,history,png]; $0.phraseGroups = ["Empty", "Work"]; $0.favoriteGroups = ["Saved"]; $0.phraseOrder = [b.id,a.id]; $0.favoriteOrder = [a.id,b.id] }
        let data = try LibraryArchive(snapshot: source.snapshot).encoded()
        XCTAssertNotNil(String(data: data, encoding: .utf8))
        let archive = try LibraryArchive.decode(data); let target = try store()
        try target.transaction { $0.preferences.language = "en"; $0.preferences.recording = false; $0.preferences.maxHistory = 1 }
        let preferences = try encoded(target.snapshot.preferences)
        try target.merge(archive)
        XCTAssertEqual(try encoded(target.snapshot.clips), try encoded(source.snapshot.clips))
        XCTAssertEqual(target.snapshot.phraseGroups, source.snapshot.phraseGroups)
        XCTAssertEqual(target.snapshot.favoriteGroups, source.snapshot.favoriteGroups)
        XCTAssertEqual(target.snapshot.phraseOrder, source.snapshot.phraseOrder)
        XCTAssertEqual(target.snapshot.favoriteOrder, source.snapshot.favoriteOrder)
        XCTAssertEqual(try encoded(target.snapshot.preferences), preferences)
        XCTAssertEqual(target.snapshot.clips.count, 4) // Restore does not apply history trimming.
        let beforeRepeat = try encoded(target.snapshot)
        try target.merge(archive); XCTAssertEqual(try encoded(target.snapshot), beforeRepeat)
    }
    func testMergeKeepsExistingEditsOrdersAndCaseInsensitiveGroupIdentity() throws {
        let target = try store(); let local = clip("Local", group: "Work")
        try target.transaction { $0.clips = [local]; $0.phraseGroups = ["Work"]; $0.phraseOrder = [local.id] }
        var older = local; older.title = "Old title"
        let fresh = clip("Imported", group: "WORK")
        var snapshot = LibrarySnapshot(); snapshot.clips = [older,fresh]; snapshot.phraseGroups = ["Work", "WORK"]
        snapshot.phraseOrder = [fresh.id,older.id]; snapshot.favoriteOrder = [fresh.id,older.id]
        try target.merge(LibraryArchive(snapshot: snapshot))
        XCTAssertEqual(target.snapshot.clips.first?.title, "Local")
        XCTAssertEqual(target.snapshot.phraseGroups, ["Work"])
        XCTAssertEqual(target.snapshot.clips.last?.group, "Work")
        XCTAssertEqual(target.snapshot.phraseOrder, [local.id,fresh.id])
    }
    func testEquivalentExistingItemIsNotDuplicatedButDistinctSnippetAndArchiveDuplicatesSurvive() throws {
        let target = try store(); let local = clip("Same")
        try target.transaction { $0.clips = [local] }
        var duplicate = local; duplicate.id = UUID()
        let history = clip("Same", phrase: false)
        var snapshot = LibrarySnapshot(); snapshot.clips = [duplicate,history]
        try target.merge(LibraryArchive(snapshot: snapshot))
        XCTAssertEqual(target.snapshot.clips.count, 2)
        let empty = try store(); snapshot.clips = [local,duplicate]
        try empty.merge(LibraryArchive(snapshot: snapshot)); XCTAssertEqual(empty.snapshot.clips.count, 2)
    }
    func testPartialRestorePreservesIntentionalCopiesRegardlessOfArchiveOrder() throws {
        let local = clip("Same")
        var second = local
        second.id = UUID()
        for sequence in [[local, second], [second, local]] {
            let target = try store()
            try target.transaction { $0.clips = [local] }
            var backup = LibrarySnapshot()
            backup.clips = sequence
            let archive = LibraryArchive(snapshot: backup)
            try target.merge(archive)
            try target.merge(archive)
            XCTAssertEqual(Set(target.snapshot.clips.map(\.id)), [local.id, second.id])
        }
    }

    func testImportWithoutNewFavoritesPreservesAutomaticFavoriteOrder() throws {
        let target = try store()
        try target.transaction { $0.clips = [clip("A"), clip("B")] }
        var backup = LibrarySnapshot()
        backup.clips = [clip("New snippet", favorite: false)]
        try target.merge(LibraryArchive(snapshot: backup))
        XCTAssertTrue(target.snapshot.favoriteOrder.isEmpty)
    }

    func testImportedFormerFavoriteCanBeStarredAndExportedAgain() throws {
        let target = try store()
        try target.transaction { try $0.createGroup("Work", scope: .favorites) }
        var item = clip("Saved for later", favorite: false)
        item.favoriteGroup = "WORK"
        var backup = LibrarySnapshot()
        backup.clips = [item]
        backup.favoriteGroups = ["WORK"]
        try target.merge(LibraryArchive(snapshot: backup))
        try target.transaction { $0.clips[0].favorite = true }
        XCTAssertEqual(target.snapshot.groupCount("Work", scope: .favorites), 1)
        XCTAssertNoThrow(try LibraryArchive(snapshot: target.snapshot).encoded())
    }

    func testFileGrantsAreNotExportedOrAcceptedFromArchives() throws {
        var file = Clip(kind: .file, title: "Reference", text: "/tmp/source.txt", source: "QA", items: [[Representation("public.file-url", Data("file:///tmp/source.txt".utf8))]], bookmarks: [Data([9,8,7])])
        file.isPhrase = true
        var snapshot = LibrarySnapshot(); snapshot.clips = [file]
        var archive = LibraryArchive(snapshot: snapshot)
        XCTAssertTrue(archive.clips[0].bookmarks.isEmpty)
        archive.clips[0].bookmarks = [Data([1,2,3])]
        let target = try store(); try target.merge(archive)
        XCTAssertTrue(target.snapshot.clips[0].bookmarks.isEmpty)
        XCTAssertEqual(target.snapshot.clips[0].items, file.items)
    }
    func testInvalidFutureDuplicateAndBadOrderArchivesCannotChangeExistingData() throws {
        let target = try store(); try target.ingest(clip("Existing"))
        let before = try encoded(target.snapshot)
        var snapshot = LibrarySnapshot(); snapshot.clips = [clip("Incoming")]
        let valid = LibraryArchive(snapshot: snapshot)
        var bad = valid; bad.version = 99
        XCTAssertThrowsError(try target.merge(bad))
        bad = valid; bad.clips.append(bad.clips[0]); XCTAssertThrowsError(try target.merge(bad))
        bad = valid; bad.phraseOrder = [UUID()]; XCTAssertThrowsError(try target.merge(bad))
        bad = valid; bad.clips[0].fingerprint = "forged"; XCTAssertThrowsError(try target.merge(bad))
        XCTAssertThrowsError(try LibraryArchive.decode(Data("not json".utf8)))
        XCTAssertEqual(try encoded(target.snapshot), before)
    }
    func testMergeCapacityFailureDoesNotPublishPartialImportOrGroups() throws {
        let target = try store(); let original = clip("Keep")
        try target.transaction { $0.clips = [original] }
        let before = try encoded(target.snapshot)
        var snapshot = LibrarySnapshot(); snapshot.phraseGroups = ["Incoming"]
        for i in 0..<7 {
            var entry = Clip(kind: .image, title: "\(i)", text: "", source: "QA", items: [[Representation("public.png", Data(repeating: UInt8(i), count: 7 * 1024 * 1024))]])
            entry.isPhrase = true; entry.group = "Incoming"; snapshot.clips.append(entry)
        }
        XCTAssertThrowsError(try target.merge(LibraryArchive(snapshot: snapshot)))
        XCTAssertEqual(try encoded(target.snapshot), before)
    }
    func testExportCannotOverwriteActiveLibraryOrItsAliases() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("SparkleCopy-Export-\(UUID())")
        let url = root.appendingPathComponent("library.json"); let store = try LibraryStore(url: url)
        try store.ingest(clip("Keep")); let before = try Data(contentsOf: url)
        XCTAssertThrowsError(try store.exportArchive(to: url))
        let alias = root.appendingPathComponent("alias.json")
        try FileManager.default.createSymbolicLink(at: alias, withDestinationURL: url)
        XCTAssertThrowsError(try store.exportArchive(to: alias))
        let hard = root.appendingPathComponent("hard.json"); try FileManager.default.linkItem(at: url, to: hard)
        XCTAssertThrowsError(try store.exportArchive(to: hard))
        XCTAssertEqual(try Data(contentsOf: url), before)
        let export = root.appendingPathComponent("export.json"); try store.exportArchive(to: export)
        XCTAssertEqual(try LibraryArchive.decode(Data(contentsOf: export)).clips.map(\.id), store.snapshot.clips.map(\.id))
    }
}
