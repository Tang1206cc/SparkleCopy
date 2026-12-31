import Foundation
import CryptoKit
import Darwin

public enum ClipKind: String, Codable, CaseIterable, Sendable { case text, link, image, file }
public struct Representation: Codable, Hashable, Sendable {
    public var type: String
    public var data: Data
    public init(_ type: String, _ data: Data) { self.type = type; self.data = data }
}
public struct Clip: Codable, Identifiable, Sendable {
    public var id: UUID
    public var createdAt: Date
    public var lastUsed: Date
    public var kind: ClipKind
    public var title: String
    public var text: String
    public var source: String
    public var items: [[Representation]]
    public var bookmarks: [Data]
    public var favorite = false
    public var isPhrase = false
    public var group = ""
    public var favoriteGroup = ""
    public var fingerprint: String
    public var byteCount: Int { items.flatMap { $0 }.reduce(0) { $0 + $1.data.count } + bookmarks.reduce(0) { $0 + $1.count } }
    public init(kind: ClipKind, title: String, text: String, source: String, items: [[Representation]], bookmarks: [Data] = [], now: Date = Date()) {
        id = UUID(); createdAt = now; lastUsed = now; self.kind = kind; self.title = title
        self.text = text; self.source = source; self.items = items; self.bookmarks = bookmarks
        var hash = SHA256()
        // Length delimiters and item boundaries prevent concatenation collisions.
        for item in items {
            hash.update(data: Data("item:\(item.count):".utf8))
            for rep in item.sorted(by: { $0.type < $1.type }) {
                hash.update(data: Data("\(rep.type.utf8.count):\(rep.type):\(rep.data.count):".utf8))
                hash.update(data: rep.data)
            }
        }
        fingerprint = hash.finalize().map { String(format: "%02x", $0) }.joined()
    }
    private enum CodingKeys: String, CodingKey { case id, createdAt, lastUsed, kind, title, text, source, items, bookmarks, favorite, isPhrase, group, favoriteGroup, fingerprint }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id); createdAt = try c.decode(Date.self, forKey: .createdAt)
        lastUsed = try c.decode(Date.self, forKey: .lastUsed); kind = try c.decode(ClipKind.self, forKey: .kind)
        title = try c.decode(String.self, forKey: .title); text = try c.decode(String.self, forKey: .text)
        source = try c.decode(String.self, forKey: .source); items = try c.decode([[Representation]].self, forKey: .items)
        bookmarks = try c.decodeIfPresent([Data].self, forKey: .bookmarks) ?? []
        favorite = try c.decodeIfPresent(Bool.self, forKey: .favorite) ?? false
        isPhrase = try c.decodeIfPresent(Bool.self, forKey: .isPhrase) ?? false
        group = try c.decodeIfPresent(String.self, forKey: .group) ?? ""
        favoriteGroup = try c.decodeIfPresent(String.self, forKey: .favoriteGroup) ?? ""
        fingerprint = try c.decode(String.self, forKey: .fingerprint)
    }
    public func matches(_ query: String) -> Bool {
        ClipQuery(query).matches(self)
    }
}

public struct ClipQuery: Sendable {
    private let terms: [String]
    public init(_ query: String) { terms = query.split(whereSeparator: { $0.isWhitespace }).map(String.init) }
    public func matches(_ clip: Clip) -> Bool {
        guard !terms.isEmpty else { return true }
        let haystack = [clip.title, clip.text, clip.source, clip.group, clip.favoriteGroup].joined(separator: " ")
        return terms.allSatisfy { haystack.localizedStandardContains($0) }
    }
}
public struct Preferences: Codable, Sendable, Equatable {
    public var recording = false
    public var recordingSound = true
    public var maxHistory = 200
    public var retentionDays = 30
    public var plainText = false
    public var closeAfterCopy = true
    public var horizontal = false
    public var language = "system"
    public var shortcut = "shiftCommandV"
    public var showMenuBar = true
    public init() {}
    enum CodingKeys: String, CodingKey { case recording, recordingSound, maxHistory, retentionDays, plainText, closeAfterCopy, horizontal, language, shortcut, showMenuBar }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        recording = try c.decodeIfPresent(Bool.self, forKey: .recording) ?? false
        recordingSound = try c.decodeIfPresent(Bool.self, forKey: .recordingSound) ?? true
        maxHistory = try c.decodeIfPresent(Int.self, forKey: .maxHistory) ?? 200
        retentionDays = try c.decodeIfPresent(Int.self, forKey: .retentionDays) ?? 30
        plainText = try c.decodeIfPresent(Bool.self, forKey: .plainText) ?? false
        closeAfterCopy = try c.decodeIfPresent(Bool.self, forKey: .closeAfterCopy) ?? true
        horizontal = try c.decodeIfPresent(Bool.self, forKey: .horizontal) ?? false
        language = try c.decodeIfPresent(String.self, forKey: .language) ?? "system"
        shortcut = try c.decodeIfPresent(String.self, forKey: .shortcut) ?? "shiftCommandV"
        showMenuBar = try c.decodeIfPresent(Bool.self, forKey: .showMenuBar) ?? true
    }
}
public enum GroupScope: String, Codable, Sendable { case phrases, favorites }
public struct LibrarySnapshot: Codable, Sendable {
    public var version = 3
    public var clips: [Clip] = []
    public var phraseGroups: [String] = []
    public var favoriteGroups: [String] = []
    public var phraseOrder: [UUID] = []
    public var favoriteOrder: [UUID] = []
    public var preferences = Preferences()
    public init() {}
    enum CodingKeys: String, CodingKey { case version, clips, phraseGroups, favoriteGroups, phraseOrder, favoriteOrder, preferences }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decode(Int.self, forKey: .version)
        clips = try c.decode([Clip].self, forKey: .clips)
        preferences = try c.decode(Preferences.self, forKey: .preferences)
        phraseGroups = try c.decodeIfPresent([String].self, forKey: .phraseGroups) ?? []
        favoriteGroups = try c.decodeIfPresent([String].self, forKey: .favoriteGroups) ?? []
        phraseOrder = try c.decodeIfPresent([UUID].self, forKey: .phraseOrder) ?? []
        favoriteOrder = try c.decodeIfPresent([UUID].self, forKey: .favoriteOrder) ?? []
        phraseGroups = Self.preservingGroupOrder(phraseGroups, recovered: clips.filter(\.isPhrase).map(\.group))
        favoriteGroups = Self.preservingGroupOrder(favoriteGroups, recovered: clips.filter(\.favorite).map(\.favoriteGroup))
    }
    private static func preservingGroupOrder(_ saved: [String], recovered: [String]) -> [String] {
        var seen = Set<String>()
        return (saved + recovered.filter { !saved.contains($0) }.sorted()).filter { !$0.isEmpty && seen.insert($0).inserted }
    }
    public func groupCount(_ name: String, scope: GroupScope) -> Int {
        clips.filter { scope == .phrases ? $0.isPhrase && $0.group == name : $0.favorite && $0.favoriteGroup == name }.count
    }
    public mutating func reorderGroup(_ name: String, relativeTo target: String, after: Bool, scope: GroupScope) throws {
        var order = groups(scope)
        guard order.contains(name), order.contains(target) else { throw GroupError.missing }
        guard name != target else { return }
        order.removeAll { $0 == name }
        order.insert(name, at: order.firstIndex(of: target)! + (after ? 1 : 0))
        if scope == .phrases { phraseGroups = order } else { favoriteGroups = order }
    }
    public mutating func renameGroup(_ old: String, to proposed: String, scope: GroupScope) throws {
        let name = proposed.trimmingCharacters(in: .whitespacesAndNewlines).precomposedStringWithCanonicalMapping
        guard let index = groups(scope).firstIndex(of: old) else { throw GroupError.missing }
        guard !name.isEmpty, name.count <= 40 else { throw GroupError.invalidName }
        guard !groups(scope).contains(where: { $0 != old && $0.localizedCaseInsensitiveCompare(name) == .orderedSame }) else { throw GroupError.duplicate }
        if scope == .phrases {
            phraseGroups[index] = name
            for i in clips.indices where clips[i].isPhrase && clips[i].group == old { clips[i].group = name }
        } else {
            favoriteGroups[index] = name
            for i in clips.indices where clips[i].favoriteGroup == old { clips[i].favoriteGroup = name }
        }
    }
    /// Validate the entire selection before changing anything, including stale IDs.
    public mutating func move(_ ids: Set<UUID>, to name: String, scope: GroupScope) throws {
        guard name.isEmpty || groups(scope).contains(name) else { throw GroupError.missing }
        try validateSelection(ids, scope: scope)
        for i in clips.indices where ids.contains(clips[i].id) {
            if scope == .phrases { clips[i].group = name } else { clips[i].favoriteGroup = name }
        }
    }
    public mutating func remove(_ ids: Set<UUID>, scope: GroupScope) throws {
        try validateSelection(ids, scope: scope)
        clips.removeAll { ids.contains($0.id) }
    }
    private func validateSelection(_ ids: Set<UUID>, scope: GroupScope) throws {
        let eligible = Set(clips.filter { scope == .phrases ? $0.isPhrase : $0.favorite }.map(\.id))
        guard ids.isSubset(of: eligible) else { throw LibraryError.missing }
    }
    public func groups(_ scope: GroupScope) -> [String] { scope == .phrases ? phraseGroups : favoriteGroups }
    public mutating func createGroup(_ name: String, scope: GroupScope) throws {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines).precomposedStringWithCanonicalMapping
        guard !name.isEmpty, name.count <= 40 else { throw GroupError.invalidName }
        guard !groups(scope).contains(where: { $0.localizedCaseInsensitiveCompare(name) == .orderedSame }) else { throw GroupError.duplicate }
        if scope == .phrases { phraseGroups.append(name) }
        else { favoriteGroups.append(name) }
    }
    public mutating func deleteGroup(_ name: String, scope: GroupScope) {
        if scope == .phrases {
            phraseGroups.removeAll { $0 == name }
            for i in clips.indices where clips[i].isPhrase && clips[i].group == name { clips[i].group = "" }
        } else {
            favoriteGroups.removeAll { $0 == name }
            for i in clips.indices where clips[i].favoriteGroup == name { clips[i].favoriteGroup = "" }
        }
    }
    public mutating func move(_ id: UUID, to name: String, scope: GroupScope) throws {
        guard name.isEmpty || groups(scope).contains(name) else { throw GroupError.missing }
        guard let i = clips.firstIndex(where: { $0.id == id && (scope == .phrases ? $0.isPhrase : $0.favorite) }) else { throw LibraryError.missing }
        if scope == .phrases { clips[i].group = name } else { clips[i].favoriteGroup = name }
    }
}
public enum GroupError: Error, LocalizedError {
    case invalidName, duplicate, missing
    public var errorDescription: String? {
        switch self { case .invalidName: "分组名称须为 1 至 40 个字符。"; case .duplicate: "已存在同名分组。"; case .missing: "分组已不存在，请重新选择。" }
    }
}
public enum CopyMode: String, CaseIterable, Sendable {
    case original, plainText, withoutNewlines, withoutSpaces
    public func transform(_ text: String) -> String {
        switch self {
        case .original, .plainText: return text
        case .withoutNewlines: return String(text.unicodeScalars.filter { !CharacterSet.newlines.contains($0) })
        case .withoutSpaces: return String(text.unicodeScalars.filter { !CharacterSet.whitespaces.contains($0) })
        }
    }
}
/// Requires two short, standalone press-release cycles. Other keys/modifiers
/// and mouse use cancel the sequence; no text or key contents are retained.
public struct ModifierDoubleTap: Sendable {
    private var pressedAt: TimeInterval?
    private var firstRelease: TimeInterval?
    public init() {}
    public mutating func reset() { pressedAt = nil; firstRelease = nil }
    public mutating func update(pressed: Bool, otherModifiers: Bool, time: TimeInterval) -> Bool {
        if otherModifiers { reset(); return false }
        if pressed {
            guard pressedAt == nil else { return false }
            if let firstRelease, time - firstRelease > 0.35 { self.firstRelease = nil }
            pressedAt = time; return false
        }
        guard let start = pressedAt else { return false }
        pressedAt = nil
        guard time >= start && time - start <= 0.25 else { firstRelease = nil; return false }
        if let firstRelease, time - firstRelease <= 0.35 { self.firstRelease = nil; return true }
        firstRelease = time; return false
    }
}
public enum LibraryError: Error, LocalizedError {
    case corrupt, unsupported, oversized, capacity, missing, changed
    public var errorDescription: String? {
        switch self {
        case .corrupt: "资料无法读取。已保留原文件，停止写入以保护数据。"
        case .unsupported: "资料来自更高版本，当前版本不会覆盖它。"
        case .oversized: "单条内容超过 8 MB，未加入历史。"
        case .capacity: "资料已达到 64 MB 上限。请移除不需要的记录后重试。"
        case .missing: "未找到这条内容，请重新选择。"
        case .changed: "资料已被其他实例或外部程序更改。为保护数据，本次未保存；请退出所有 SparkleCopy 实例后重新打开。"
        }
    }
}
/// Access only from the application's dedicated serial worker. A failed write
/// never publishes partial mutations; invalid/future files are never overwritten.
public final class LibraryStore {
    public private(set) var snapshot: LibrarySnapshot
    private let url: URL
    private var persistedData: Data?
    public static let itemLimit = 8 * 1024 * 1024
    public static let storageLimit = 64 * 1024 * 1024
    // An unreadable sandbox container must never be mistaken for a new library.
    private static func readIfPresent(_ url: URL, options: Data.ReadingOptions = []) throws -> Data? {
        do {
            if options.isEmpty, let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size > storageLimit {
                throw LibraryError.capacity
            }
            return try Data(contentsOf: url, options: options)
        }
        catch CocoaError.fileReadNoSuchFile { return nil }
    }
    public init(url: URL) throws {
        self.url = url
        // Retain independent bytes, not a mapping of an externally mutable file.
        if let data = try Self.readIfPresent(url) {
            guard data.count <= Self.storageLimit else { throw LibraryError.capacity }
            do { snapshot = try JSONDecoder().decode(LibrarySnapshot.self, from: data) }
            catch { throw LibraryError.corrupt }
            guard (1...3).contains(snapshot.version) else { throw LibraryError.unsupported }
            guard Set(snapshot.clips.map(\.id)).count == snapshot.clips.count else { throw LibraryError.corrupt }
            persistedData = data
        } else { snapshot = LibrarySnapshot() }
    }
    public func transaction(_ change: (inout LibrarySnapshot) throws -> Void) throws {
        try commit(cancelled: { false }, change)
    }
    private func commit(cancelled: () -> Bool, _ change: (inout LibrarySnapshot) throws -> Void) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        // A stable sidecar is necessary: atomic replacement changes the JSON's
        // inode. Serialize writers across processes, then reject stale snapshots
        // rather than silently replacing another instance's saved user data.
        let descriptor = Darwin.open(url.appendingPathExtension("lock").path, O_WRONLY | O_CREAT | O_CLOEXEC | O_NOFOLLOW, 0o600)
        guard descriptor >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        defer { Darwin.close(descriptor) }
        guard flock(descriptor, LOCK_EX) == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        defer { flock(descriptor, LOCK_UN) }
        guard try Self.readIfPresent(url, options: .mappedIfSafe) == persistedData else { throw LibraryError.changed }
        if cancelled() { throw CancellationError() }
        var proposed = snapshot
        proposed.version = 3
        try change(&proposed)
        proposed.normalizeOrders()
        guard proposed.clips.allSatisfy({ $0.byteCount <= Self.itemLimit }) else { throw LibraryError.oversized }
        let encoder = JSONEncoder()
        encoder.outputFormatting = .withoutEscapingSlashes
        let data = try encoder.encode(proposed)
        guard data.count <= Self.storageLimit else { throw LibraryError.capacity }
        // A pause during encoding still cancels the pending capture.
        if cancelled() { throw CancellationError() }
        try data.write(to: url, options: [.atomic])
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        snapshot = proposed
        persistedData = data
    }
    public func updatePreferences(_ change: (inout Preferences) -> Void) throws {
        var next = snapshot.preferences
        change(&next)
        guard next != snapshot.preferences else { return }
        try transaction { $0.preferences = next }
    }
    public var storedBytes: Int { persistedData?.count ?? 0 }

    // Only a pause may be rebased. Never overwrite unrelated edits or recreate
    // a disappeared database. Publish the fresh snapshot only after committing.
    public func setRecording(_ enabled: Bool) throws {
        do { try transaction { $0.preferences.recording = enabled } }
        catch LibraryError.changed where !enabled {
            let latest = try LibraryStore(url: url)
            guard latest.persistedData != nil else { throw LibraryError.changed }
            try latest.transaction { $0.preferences.recording = false }
            snapshot = latest.snapshot
            persistedData = latest.persistedData
        }
    }
    public func ingest(_ clip: Clip, now: Date = Date(), cancelled: () -> Bool = { false }) throws {
        guard clip.byteCount <= Self.itemLimit else { throw LibraryError.oversized }
        try commit(cancelled: cancelled) { state in
            if let idx = state.clips.firstIndex(where: { !$0.isPhrase && $0.fingerprint == clip.fingerprint }) {
                state.clips[idx].lastUsed = now
                let fileCount = clip.items.flatMap { $0 }.filter { $0.type == "public.file-url" }.count
                if clip.kind == .file, fileCount > 0, clip.bookmarks.count == fileCount {
                    state.clips[idx].bookmarks = clip.bookmarks
                }
            } else { state.clips.insert(clip, at: 0) }
            Self.trim(&state, now: now)
        }
    }
    public static func trim(_ state: inout LibrarySnapshot, now: Date) {
        if state.preferences.retentionDays > 0 {
            let cutoff = now.addingTimeInterval(-Double(state.preferences.retentionDays) * 86400)
            state.clips.removeAll { !$0.favorite && !$0.isPhrase && $0.lastUsed < cutoff }
        }
        let ordinary = state.clips.filter { !$0.favorite && !$0.isPhrase }
            .sorted { $0.lastUsed > $1.lastUsed }
        let overflow = Set(ordinary.dropFirst(max(1, state.preferences.maxHistory)).map(\.id))
        state.clips.removeAll { overflow.contains($0.id) }
    }
    public func remove(_ id: UUID) throws {
        try transaction { state in state.clips.removeAll { $0.id == id } }
    }
    public func clearClipboardHistory() throws {
        try transaction { state in
            state.clips.removeAll { !$0.favorite && !$0.isPhrase }
        }
    }
    public func exportArchive(to destination: URL) throws {
        try exportPlan().write(to: destination)
    }
    public func exportPlan() -> LibraryExportPlan { LibraryExportPlan(snapshot: snapshot, libraryURL: url) }
}
public enum ClipboardPrivacy {
    public static let ignoredTypes: Set<String> = [
        "org.nspasteboard.ConcealedType", "org.nspasteboard.TransientType",
        "org.nspasteboard.AutoGeneratedType", "com.agilebits.onepassword",
        "com.typeit4me.clipping", "com.sparklecopy.own"
    ]
    public static func shouldIgnore(_ types: [String]) -> Bool { !ignoredTypes.isDisjoint(with: types) }
}
