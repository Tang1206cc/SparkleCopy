import XCTest
@testable import CopyCore

final class GroupManagementTests: XCTestCase {
    private func clip(_ title: String, phrase: Bool = true, favorite: Bool = true) -> Clip {
        var clip = Clip(kind: .text, title: title, text: title, source: "QA", items: [[Representation("public.utf8-plain-text", Data(title.utf8))]])
        clip.isPhrase = phrase; clip.favorite = favorite; clip.group = "Work"; clip.favoriteGroup = "Work"
        return clip
    }
    func testOrderSurvivesRenameRestartAndArchiveMergeInBothScopes() throws {
        for scope in [GroupScope.phrases, .favorites] {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("GroupTests-\(UUID())/library.json")
            let store = try LibraryStore(url: url)
            try store.transaction { state in
                state.clips = [clip("A"), clip("B")]
                state.phraseGroups = ["Work", "Empty"]; state.favoriteGroups = ["Work", "Empty"]
                try state.createGroup("Z", scope: scope)
                try state.reorderGroup("Z", relativeTo: "Work", after: false, scope: scope)
                try state.renameGroup("Work", to: "  Renamed  ", scope: scope)
            }
            let state = try LibraryStore(url: url).snapshot
            XCTAssertEqual(state.groups(scope), ["Z", "Renamed", "Empty"])
            XCTAssertEqual(state.groupCount("Renamed", scope: scope), 2)
            XCTAssertEqual(state.groups(scope == .phrases ? .favorites : .phrases), ["Work", "Empty"])
            XCTAssertTrue(state.clips.allSatisfy { scope == .phrases ? $0.favoriteGroup == "Work" : $0.group == "Work" })
            var incoming = LibrarySnapshot(); incoming.phraseGroups = ["IncomingZ", "IncomingA"]; incoming.favoriteGroups = incoming.phraseGroups
            try store.merge(LibraryArchive(snapshot: incoming))
            XCTAssertEqual(store.snapshot.groups(scope), ["Z", "Renamed", "Empty", "IncomingZ", "IncomingA"])
            let roundTrip = try LibraryArchive.decode(LibraryArchive(snapshot: store.snapshot).encoded())
            XCTAssertEqual(scope == .phrases ? roundTrip.phraseGroups : roundTrip.favoriteGroups, store.snapshot.groups(scope))
            try store.transaction { $0.deleteGroup("Renamed", scope: scope) }
            XCTAssertEqual(store.snapshot.groupCount("", scope: scope), 2)
            XCTAssertEqual(store.snapshot.clips.count, 2)
        }
    }
    func testDecodePreservesSavedOrderDeduplicatesAndRecoversMissingGroups() throws {
        var state = LibrarySnapshot(); var a = clip("A"); a.group = "Recovered"
        state.clips = [a]; state.phraseGroups = ["Z", "A", "Z", ""]
        let decoded = try JSONDecoder().decode(LibrarySnapshot.self, from: JSONEncoder().encode(state))
        XCTAssertEqual(decoded.phraseGroups, ["Z", "A", "Recovered"])
    }
    func testRenameValidationIsAtomicAndRetainsPositionAndItemOrders() throws {
        var state = LibrarySnapshot(); let a = clip("A")
        state.clips = [a]; state.phraseGroups = ["Work", "Other"]; state.phraseOrder = [a.id]
        for invalid in ["", "  ", String(repeating: "a", count: 41), "OTHER"] {
            XCTAssertThrowsError(try state.renameGroup("Work", to: invalid, scope: .phrases))
            XCTAssertEqual(state.phraseGroups, ["Work", "Other"])
            XCTAssertEqual(state.clips[0].group, "Work")
        }
        XCTAssertThrowsError(try state.renameGroup("Missing", to: "New", scope: .phrases))
        try state.renameGroup("Work", to: "work", scope: .phrases)
        XCTAssertEqual(state.phraseGroups, ["work", "Other"])
        XCTAssertEqual(state.phraseOrder, [a.id])
        XCTAssertEqual(state.clips[0].id, a.id)
    }
    func testBatchMoveAndDeleteValidateEntireSelectionAndKeepOtherScope() throws {
        for scope in [GroupScope.phrases, .favorites] {
            var state = LibrarySnapshot()
            let a = clip("A"), b = clip("B"), history = clip("History", phrase: false, favorite: false)
            state.clips = [a, b, history]; state.phraseGroups = ["Work", "Target"]; state.favoriteGroups = state.phraseGroups
            let ids: Set<UUID> = [a.id, b.id]
            XCTAssertThrowsError(try state.move(ids.union([history.id]), to: "Target", scope: scope))
            XCTAssertEqual(state.groupCount("Work", scope: scope), 2)
            XCTAssertThrowsError(try state.move(ids, to: "Missing", scope: scope))
            try state.move(ids, to: "Target", scope: scope)
            XCTAssertEqual(state.groupCount("Target", scope: scope), 2)
            XCTAssertEqual(state.groupCount("Work", scope: scope == .phrases ? .favorites : .phrases), 2)
            XCTAssertThrowsError(try state.remove(ids.union([UUID()]), scope: scope))
            XCTAssertEqual(state.clips.count, 3)
            try state.remove(ids, scope: scope)
            state.normalizeOrders()
            XCTAssertEqual(state.clips.map(\.id), [history.id])
            XCTAssertEqual(state.groups(scope), ["Work", "Target"])
        }
    }
}
