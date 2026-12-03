import Foundation

extension LibrarySnapshot {
    public func orderedClips(_ scope: GroupScope) -> [Clip] {
        let eligible = clips.filter { scope == .phrases ? $0.isPhrase : $0.favorite }
            .sorted { $0.lastUsed > $1.lastUsed }
        let saved = scope == .phrases ? phraseOrder : favoriteOrder
        let byID = Dictionary(uniqueKeysWithValues: eligible.map { ($0.id, $0) })
        var seen = Set<UUID>()
        let ordered = saved.compactMap { id -> Clip? in
            guard seen.insert(id).inserted else { return nil }; return byID[id]
        }
        // New entries keep the existing newest-first behavior above saved items.
        return eligible.filter { !seen.contains($0.id) } + ordered
    }
    public mutating func normalizeOrders() {
        func valid(_ order: [UUID], _ ids: Set<UUID>) -> [UUID] {
            var seen = Set<UUID>()
            return order.filter { ids.contains($0) && seen.insert($0).inserted }
        }
        phraseOrder = valid(phraseOrder, Set(clips.filter(\.isPhrase).map(\.id)))
        favoriteOrder = valid(favoriteOrder, Set(clips.filter(\.favorite).map(\.id)))
    }
    public mutating func reorder(_ id: UUID, relativeTo target: UUID, after: Bool, scope: GroupScope) throws {
        guard id != target else { return }
        var order = orderedClips(scope).map(\.id)
        guard order.contains(id), order.contains(target) else { throw LibraryError.missing }
        order.removeAll { $0 == id }
        let index = order.firstIndex(of: target)!
        order.insert(id, at: index + (after ? 1 : 0))
        if scope == .phrases { phraseOrder = order } else { favoriteOrder = order }
    }
    public mutating func resetOrder(_ scope: GroupScope) {
        if scope == .phrases { phraseOrder = [] } else { favoriteOrder = [] }
    }
}

/// Ascending coordinates along the list axis, including spaces between rows.
/// The dragged item's vacant cell remains in the layout until a drop commits.
public struct ReorderItemFrame: Sendable {
    public let id: UUID
    public let lower: Double, upper: Double
    public init(id: UUID, lower: Double, upper: Double) { self.id = id; self.lower = lower; self.upper = upper }
}
public struct ReorderInsertion: Equatable, Sendable {
    public let target: UUID
    public let after: Bool
    public let position: Double
    public static func resolve(at point: Double, frames: [ReorderItemFrame], excluding source: UUID) -> Self? {
        let sorted = frames.sorted { $0.lower < $1.lower }
        guard point.isFinite, let first = sorted.first, let last = sorted.last else { return nil }
        let index = sorted.firstIndex(where: { point < ($0.lower + $0.upper) / 2 }) ?? sorted.count
        let edge = index == 0 ? first.lower - 2 : index == sorted.count ? last.upper + 2
            : (sorted[index - 1].upper + sorted[index].lower) / 2
        if let next = sorted.dropFirst(index).first(where: { $0.id != source }) {
            return Self(target: next.id, after: false, position: edge)
        }
        if let previous = sorted.prefix(index).last(where: { $0.id != source }) {
            return Self(target: previous.id, after: true, position: edge)
        }
        return nil
    }
}

public enum ArchiveError: Error, LocalizedError {
    case invalid, unsupported, tooLarge, libraryDestination
    public var errorDescription: String? {
        switch self {
        case .invalid: "导入文件无效或已损坏，现有数据未更改。"
        case .unsupported: "不支持此数据文件的格式或版本，现有数据未更改。"
        case .tooLarge: "数据文件过大，现有数据未更改。"
        case .libraryDestination: "请选择其他导出位置，不能覆盖正在使用的资料文件。"
        }
    }
}

/// UTF-8 JSON, explicitly labelled lossless numeric dates and Base64 payloads. Preferences and
/// machine-specific file grants are deliberately excluded from portable data.
public struct LibraryArchive: Codable, Sendable {
    public var format = "com.sparklecopy.data"
    public var version = 1
    public var dateEncoding = "seconds-since-2001-01-01T00:00:00Z"
    public var exportedAt = Date()
    public var clips: [Clip]
    public var phraseGroups: [String]
    public var favoriteGroups: [String]
    public var phraseOrder: [UUID]
    public var favoriteOrder: [UUID]
    public static let sizeLimit = 96 * 1024 * 1024

    public init(snapshot: LibrarySnapshot) {
        clips = snapshot.clips.map { clip in var portable = clip; portable.bookmarks = []; return portable }
        phraseGroups = snapshot.phraseGroups; favoriteGroups = snapshot.favoriteGroups
        phraseOrder = snapshot.orderedClips(.phrases).map(\.id)
        favoriteOrder = snapshot.orderedClips(.favorites).map(\.id)
    }
    public func encoded() throws -> Data {
        try validate()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let data = try encoder.encode(self)
        guard data.count <= Self.sizeLimit else { throw ArchiveError.tooLarge }
        return data
    }
    public static func decode(_ data: Data) throws -> Self {
        guard data.count <= sizeLimit else { throw ArchiveError.tooLarge }
        let decoder = JSONDecoder()
        let archive: Self
        do { archive = try decoder.decode(Self.self, from: data) }
        catch { throw ArchiveError.invalid }
        try archive.validate()
        return archive
    }
    public func validate() throws {
        guard format == "com.sparklecopy.data", version == 1, dateEncoding == "seconds-since-2001-01-01T00:00:00Z" else { throw ArchiveError.unsupported }
        let ids = Set(clips.map(\.id))
        guard ids.count == clips.count else { throw ArchiveError.invalid }
        let allowed = Set(["public.utf8-plain-text", "public.rtf", "public.html", "public.png", "public.tiff", "public.file-url", "public.url"])
        for clip in clips {
            guard clip.byteCount <= LibraryStore.itemLimit, !clip.items.isEmpty,
                  clip.items.allSatisfy({ !$0.isEmpty && $0.allSatisfy { allowed.contains($0.type) } }),
                  clip.createdAt.timeIntervalSince1970.isFinite, clip.lastUsed.timeIntervalSince1970.isFinite,
                  clip.fingerprint == Clip(kind: clip.kind, title: clip.title, text: clip.text, source: clip.source, items: clip.items).fingerprint else { throw ArchiveError.invalid }
        }
        for groups in [phraseGroups, favoriteGroups] {
            guard Set(groups).count == groups.count,
                  groups.allSatisfy({ !$0.isEmpty && $0.count <= 40 && $0 == $0.trimmingCharacters(in: .whitespacesAndNewlines).precomposedStringWithCanonicalMapping }) else { throw ArchiveError.invalid }
        }
        guard clips.allSatisfy({ (!$0.isPhrase || $0.group.isEmpty || phraseGroups.contains($0.group)) && (!$0.favorite || $0.favoriteGroup.isEmpty || favoriteGroups.contains($0.favoriteGroup)) }) else { throw ArchiveError.invalid }
        for (order, eligible) in [(phraseOrder, Set(clips.filter(\.isPhrase).map(\.id))), (favoriteOrder, Set(clips.filter(\.favorite).map(\.id)))] {
            guard Set(order).count == order.count, Set(order) == eligible else { throw ArchiveError.invalid }
        }
    }
}

/// Only value data leaves the storage worker. External file I/O can run on a
/// separate queue without blocking clipboard recording or library transactions.
public struct LibraryExportPlan: Sendable {
    private let snapshot: LibrarySnapshot
    private let libraryURL: URL
    public init(snapshot: LibrarySnapshot, libraryURL: URL) { self.snapshot = snapshot; self.libraryURL = libraryURL }
    public func write(to destination: URL) throws {
        let source = libraryURL.resolvingSymlinksInPath().standardizedFileURL
        let target = destination.resolvingSymlinksInPath().standardizedFileURL
        guard source != target else { throw ArchiveError.libraryDestination }
        let sourceID = try? source.resourceValues(forKeys: [.fileResourceIdentifierKey]).fileResourceIdentifier
        let targetID = try? target.resourceValues(forKeys: [.fileResourceIdentifierKey]).fileResourceIdentifier
        if let sourceID = sourceID as? NSObject, let targetID = targetID as? NSObject, sourceID.isEqual(targetID) { throw ArchiveError.libraryDestination }
        let data = try LibraryArchive(snapshot: snapshot).encoded()
        try data.write(to: destination, options: .atomic)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: destination.path)
    }
}

extension LibraryStore {
    /// One atomic transaction; no trimming or preference changes during restore.
    public func merge(_ archive: LibraryArchive) throws {
        try archive.validate()
        try transaction { state in
            let existing = state.clips
            let ids = Set(existing.map(\.id))
            // Reserve exact ID matches first. Each remaining local entry can
            // account for at most one equivalent copy in the incoming backup.
            let incomingIDs = Set(archive.clips.map(\.id))
            var unmatched: [ArchiveIdentity: Int] = [:]
            for clip in existing where !incomingIDs.contains(clip.id) {
                unmatched[ArchiveIdentity(clip), default: 0] += 1
            }
            let previousPhrases = state.orderedClips(.phrases).map(\.id)
            let previousFavorites = state.orderedClips(.favorites).map(\.id)
            func mergeGroups(_ incoming: [String], into groups: inout [String]) -> [String: String] {
                func key(_ value: String) -> String { value.folding(options: .caseInsensitive, locale: .current) }
                var canonical = Dictionary(groups.map { (key($0), $0) }, uniquingKeysWith: { first, _ in first })
                var mapping: [String: String] = [:]
                for name in incoming {
                    if let existing = canonical[key(name)] { mapping[name] = existing }
                    else { groups.append(name); canonical[key(name)] = name; mapping[name] = name }
                }
                return mapping
            }
            let phraseGroups = mergeGroups(archive.phraseGroups, into: &state.phraseGroups)
            let favoriteGroups = mergeGroups(archive.favoriteGroups, into: &state.favoriteGroups)
            var added = Set<UUID>()
            for var clip in archive.clips {
                guard !ids.contains(clip.id) else { continue }
                if clip.isPhrase, !clip.group.isEmpty { clip.group = phraseGroups[clip.group] ?? clip.group }
                // Removing a star remembers its group for the next time it is starred.
                if !clip.favoriteGroup.isEmpty { clip.favoriteGroup = favoriteGroups[clip.favoriteGroup] ?? "" }
                // Preserve deliberately separate history/snippet copies and
                // same-content snippets in different groups.
                let identity = ArchiveIdentity(clip)
                if let count = unmatched[identity], count > 0 {
                    unmatched[identity] = count - 1
                    continue
                }
                clip.bookmarks = [] // Imported bytes must never grant file access.
                state.clips.append(clip); added.insert(clip.id)
            }
            let newPhrases = archive.phraseOrder.filter(added.contains)
            let newFavorites = archive.favoriteOrder.filter(added.contains)
            if !newPhrases.isEmpty { state.phraseOrder = previousPhrases + newPhrases }
            if !newFavorites.isEmpty { state.favoriteOrder = previousFavorites + newFavorites }
        }
    }
}

private struct ArchiveIdentity: Hashable {
    let fingerprint: String, title: String, text: String, group: String, favoriteGroup: String
    let isPhrase: Bool, favorite: Bool
    init(_ clip: Clip) {
        fingerprint = clip.fingerprint; title = clip.title; text = clip.text
        group = clip.group; favoriteGroup = clip.favoriteGroup
        isPhrase = clip.isPhrase; favorite = clip.favorite
    }
}
