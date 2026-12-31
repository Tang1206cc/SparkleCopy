import AppKit
import SwiftUI
import Combine
#if SWIFT_PACKAGE
import CopyCore
#endif
import ServiceManagement
import CoreGraphics
import ImageIO
import libxml2

/// All LibraryStore access is serialized here; no store crosses back to the UI.
private final class StorageWorker: @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.sparklecopy.storage", qos: .userInitiated)
    private var store: LibraryStore?
    func load(_ url: URL, seed: LibrarySnapshot? = nil, completion: @escaping (Result<(LibrarySnapshot, Int), Error>) -> Void) {
        queue.async {
            do { let store = try LibraryStore(url: url); if let seed { try store.transaction { $0 = seed } }; self.store = store; completion(.success((store.snapshot, store.storedBytes))) }
            catch { completion(.failure(error)) }
        }
    }
    func edit(_ action: @escaping (LibraryStore) throws -> Void, completion: @escaping (Result<(LibrarySnapshot, Int), Error>) -> Void) {
        queue.async {
            guard let store = self.store else { return }
            do { try action(store); completion(.success((store.snapshot, store.storedBytes))) }
            catch { completion(.failure(error)) }
        }
    }
    func flush() { queue.sync {} }
    func read<T>(_ action: @escaping (LibraryStore) throws -> T, completion: @escaping (Result<T, Error>) -> Void) {
        queue.async {
            guard let store = self.store else { completion(.failure(LibraryError.missing)); return }
            do { completion(.success(try action(store))) } catch { completion(.failure(error)) }
        }
    }
}

final class ClipImagePreview {
    let thumbnail: NSImage
    let pixelSize: CGSize?
    init(thumbnail: NSImage, pixelSize: CGSize?) {
        self.thumbnail = thumbnail
        self.pixelSize = pixelSize
    }
}

enum ClipboardAccess { case allowed, denied, pending }
@MainActor final class AppModel: ObservableObject {
    lazy var updates = UpdateModel()
    let legal = LegalWindow()
    private(set) var revision: UInt64 = 0
    @Published var state = LibrarySnapshot() { didSet { revision &+= 1 } }
    private(set) var libraryBytes = 0
    enum DataTransferPhase { case idle, choosing, processing }
    @Published var dataTransferPhase: DataTransferPhase = .idle
    var dataTransferBusy: Bool { dataTransferPhase != .idle }
    struct GroupRename { let scope: GroupScope; let old: String; let name: String }
    let groupRenamed = PassthroughSubject<GroupRename, Never>()
    lazy var clipDragCoordinator = ClipDragCoordinator(model: self)
    var suppressReorderClick = false
    func readStore<T>(_ action: @escaping (LibraryStore) throws -> T, completion: @escaping (Result<T, Error>) -> Void) {
        guard ready, !preview else { completion(.failure(LibraryError.missing)); return }
        storage.read(action) { result in DispatchQueue.main.async { completion(result) } }
    }
    var displayLanguage: String { Localization.effectiveLanguage(state.preferences.language) }
    func refreshSystemLanguage() {
        let updated = Localization.resolveSystemLanguage(Locale.preferredLanguages)
        guard updated != Localization.systemLanguage else { return }
        Localization.systemLanguage = updated
        if state.preferences.language == "system" {
            objectWillChange.send()
            Localization.language = "system"
            onShortcutChanged?()
        }
    }
    @Published var mainPage: Page = .history
    @Published var quickPage: Page = .history
    @Published var ready = false
    @Published var loadFailure: String?
    @Published var message: String?
    @Published var notice = ""
    private var noticeID = UUID()
    private(set) var copiedClipID: UUID?
    @Published var permissionDenied = false
    // A pause is a privacy boundary, even while the durable preference is queued.
    @Published private var requestedRecording: Bool?
    private var recordingRequest = UUID()
    private var latestCapture = UUID()
    private var captureSession = Progress(totalUnitCount: 1)
    private var pendingCaptureBytes = 0
    private func invalidateCaptures() {
        captureSession.cancel()
        captureSession = Progress(totalUnitCount: 1)
        latestCapture = UUID()
    }
    private var requestAccessOnNextCopy = false
    private let pauseDefaults: UserDefaults?
    private static let pauseKey = "recordingPausePending"
    @Published private(set) var pausePending = false
    @Published private(set) var unsavedCapture = false
    var isRecording: Bool { requestedRecording ?? state.preferences.recording }
    @Published var clipboardAccess = ClipboardAccess.pending
    @Published var shortcutFailed = false
    @Published var modifierAccess: Bool
    private let modifierAccessCheck: () -> Bool
    @Published var showModifierPermissionPrompt = false
    private var modifierPermissionPromptOffered = false
    @Published var loginEnabled = SMAppService.mainApp.status == .enabled
    var onShortcutChanged: (() -> Void)?
    var onMenuBarChanged: (() -> Void)?
    var onLayoutChanged: (() -> Void)?
    var onCopy: (() -> Void)?
    private let storage = StorageWorker()
    private var pendingWrites = 0
    private var finishQuit: ((Bool) -> Void)?
    var waitingToQuit: Bool { finishQuit != nil }

    // AppKit keeps processing events while writes finish. No blocking sync on quit.
    func waitForWrites(_ reply: @escaping (Bool) -> Void) -> Bool {
        guard pendingWrites > 0 else { return false }
        finishQuit = reply
        return true
    }
    func cancelQuit() {
        let reply = finishQuit
        finishQuit = nil
        reply?(false)
    }
    private lazy var recordingSound: NSSound? = {
        let sound = NSSound(named: NSSound.Name("Glass"))
        sound?.volume = 0.3
        return sound
    }()
    private var timer: Timer?
    private var lastAccessRefresh = Date.distantPast
    private var lastChangeCount = NSPasteboard.general.changeCount
    private let imageCache = NSCache<NSString, ClipImagePreview>()
    private let thumbnailQueue = DispatchQueue(label: "com.sparklecopy.thumbnails", qos: .userInitiated)
    private var readableTextCache: [String: String] = [:]
    private let observesSystemClipboard: Bool
    let preview: Bool
    let testing: Bool
    private var originalClipboard: [[Representation]]?
    private var lastOwnWriteCount: Int?
    private var ownWriteCounts: [NSPasteboard.Name: Int] = [:]
    init(preview: Bool = false, testing: Bool = false, testLibraryURL: URL? = nil,
         pauseDefaults: UserDefaults? = nil, modifierAccessCheck: @escaping () -> Bool = { CGPreflightListenEventAccess() }) {
        self.preview = preview; self.testing = testing
        self.pauseDefaults = testing || preview ? pauseDefaults : .standard
        // Independent of library.json so even a failed write stays paused on relaunch.
        if self.pauseDefaults?.bool(forKey: Self.pauseKey) == true {
            requestedRecording = false
            pausePending = true
        }
        observesSystemClipboard = !testing || ProcessInfo.processInfo.arguments.contains("--ui-test")
        // Isolated UI checks can display the unapproved state without changing TCC.
        let simulateMissingAccess = testing && ProcessInfo.processInfo.arguments.contains("--ui-test-no-input-monitoring")
        let accessCheck: () -> Bool = simulateMissingAccess ? { false } : modifierAccessCheck
        self.modifierAccessCheck = accessCheck; self.modifierAccess = accessCheck()
        refreshClipboardAccess()
        if preview {
            state = Self.previewState(); ready = true
            return
        }
        let normalURL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("SparkleCopy", isDirectory: true).appendingPathComponent("library.json")
        let arguments = ProcessInfo.processInfo.arguments
        var session = UUID()
        if testing, let i = arguments.firstIndex(of: "--ui-test-session"), i + 1 < arguments.count,
           let specified = UUID(uuidString: arguments[i + 1]) { session = specified }
        let url = testing ? (testLibraryURL ?? FileManager.default.temporaryDirectory.appendingPathComponent("SparkleCopy-UI-\(session)/library.json")) : normalURL
        let seed = testing && !FileManager.default.fileExists(atPath: url.path) ? Self.previewState() : nil
        if testing { print("QA_LIBRARY \(url.path)"); fflush(stdout) }
        storage.load(url, seed: seed) { [weak self] result in
            DispatchQueue.main.async {
                guard let self else { return }
                switch result {
                case .success(let (state, bytes)):
                    self.libraryBytes = bytes
                    Localization.language = state.preferences.language
                    self.state = self.restoringReadableText(state); self.ready = true; self.onShortcutChanged?(); self.onMenuBarChanged?()
                    self.offerModifierPermissionIfNeeded()
                case .failure(let error):
                    self.loadFailure = L(error.localizedDescription); self.message = self.loadFailure
                }
            }
        }
        timer = Timer.scheduledTimer(withTimeInterval: 0.7, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.poll(); self?.refreshAccessIfNeeded() }
        }
        timer?.tolerance = 0.2
    }
    // terminateLater enters AppKit's modal loop. A quit initiated on the main
    // dispatch queue can block that queue until reply(), so schedule completion
    // directly on the run loop in both normal and modal modes, in write order.
    nonisolated private static func publishWrite(_ publish: @escaping @MainActor () -> Void) {
        RunLoop.main.perform(inModes: [.common, .modalPanel]) {
            MainActor.assumeIsolated { publish() }
        }
        CFRunLoopWakeUp(CFRunLoopGetMain())
    }
    func edit(recordedClipboard: Bool = false, onFailure: ((Error) -> Void)? = nil, willPublish: ((LibrarySnapshot) -> Void)? = nil, completion: ((Bool) -> Void)? = nil, _ action: @escaping (LibraryStore) throws -> Void) {
        guard !preview, ready, !waitingToQuit else { completion?(false); return }
        pendingWrites += 1
        storage.edit(action) { [weak self] result in
            Self.publishWrite {
                guard let self else { return }
                defer {
                    self.pendingWrites -= 1
                    if self.pendingWrites == 0, let reply = self.finishQuit {
                        self.finishQuit = nil
                        reply(true)
                    }
                }
                switch result {
                case .success(let (updated, bytes)):
                    self.libraryBytes = bytes
                    let changed = self.state.preferences.shortcut != updated.preferences.shortcut || self.state.preferences.language != updated.preferences.language
                    let menuBarChanged = self.state.preferences.showMenuBar != updated.preferences.showMenuBar
                    let layoutChanged = self.state.preferences.horizontal != updated.preferences.horizontal
                    Localization.language = updated.preferences.language
                    if !self.notice.isEmpty { self.notice = L("已拷贝，按 ⌘V 粘贴") }
                    willPublish?(updated)
                    self.state = self.restoringReadableText(updated)
                    if changed { self.onShortcutChanged?() }
                    if layoutChanged { self.onLayoutChanged?() }
                    if menuBarChanged { self.onMenuBarChanged?() }
                    if recordedClipboard && updated.preferences.recordingSound {
                        let played = self.recordingSound?.play() ?? false
                        if self.testing { print("QA_RECORDING_SOUND played=\(played)"); fflush(stdout) }
                    }
                    completion?(true)
                case .failure(let error):
                    if !(error is CancellationError) { self.cancelQuit() }
                    if let onFailure { onFailure(error) } else { self.message = L(error.localizedDescription) }
                    completion?(false)
                }
            }
        }
    }
    func flush() { storage.flush() }
    func restoreTestClipboard() {
        guard testing, let originalClipboard else { return }
        let pb = NSPasteboard.general
        guard pb.changeCount == lastOwnWriteCount else { return }
        let output = originalClipboard.map { reps in let item = NSPasteboardItem(); for rep in reps { item.setData(rep.data, forType: .init(rep.type)) }; return item }
        pb.clearContents(); if !output.isEmpty { pb.writeObjects(output) }
    }
    var recordingStatus: String {
        if pausePending { return "已暂停，设置未保存" }
        guard isRecording else { return "记录已暂停" }
        if unsavedCapture { return "上一条未保存" }
        if #available(macOS 15.4, *), NSPasteboard.general.accessBehavior != .alwaysAllow { return "等待剪贴板授权" }
        return "正在记录"
    }
    func refreshAccessIfNeeded() {
        let now = Date()
        guard now.timeIntervalSince(lastAccessRefresh) >= 5 else { return }
        lastAccessRefresh = now; refreshModifierAccess(); refreshClipboardAccess()
    }
    func refreshModifierAccess() {
        updateModifierAccess(modifierAccessCheck())
    }
    func updateModifierAccess(_ allowed: Bool) {
        if allowed && showModifierPermissionPrompt { showModifierPermissionPrompt = false }
        if allowed != modifierAccess { modifierAccess = allowed; onShortcutChanged?() }
    }
    var usesDoubleModifierShortcut: Bool {
        ["doubleCommand", "doubleOption"].contains(state.preferences.shortcut)
    }
    func offerModifierPermissionIfNeeded() {
        guard !preview, usesDoubleModifierShortcut, !modifierAccess, !modifierPermissionPromptOffered else { return }
        modifierPermissionPromptOffered = true
        showModifierPermissionPrompt = true
    }
    func setShortcut(_ selection: String) {
        edit(completion: { [weak self] saved in
            guard saved, let self, self.state.preferences.shortcut == selection else { return }
            self.refreshModifierAccess()
            if self.usesDoubleModifierShortcut { self.offerModifierPermissionIfNeeded() }
            else { self.showModifierPermissionPrompt = false }
        }) { store in try store.transaction { $0.preferences.shortcut = selection } }
    }
    func requestModifierAccess() {
        guard usesDoubleModifierShortcut else { return }
        showModifierPermissionPrompt = false
        _ = CGRequestListenEventAccess()
        let previousAccess = modifierAccess
        refreshModifierAccess()
        // Retry registration even when authorization was already granted.
        if modifierAccess == previousAccess { onShortcutChanged?() }
        if !modifierAccess {
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent")!)
        }
    }
    func refreshClipboardAccess() {
        if #available(macOS 15.4, *) {
            let behavior = NSPasteboard.general.accessBehavior
            let current: ClipboardAccess = behavior == .alwaysAllow ? .allowed : behavior == .alwaysDeny ? .denied : .pending
            if clipboardAccess != current {
                if observesSystemClipboard, clipboardAccess == .allowed, current != .allowed { invalidateCaptures() }
                clipboardAccess = current
            }
        }
    }
    func preference(_ change: @escaping (inout Preferences) -> Void) {
        edit { try $0.updatePreferences(change) }
    }
    func setRecording(_ enabled: Bool) {
        setRecording(enabled, pasteboard: .general)
    }
    func setRecording(_ enabled: Bool, pasteboard: NSPasteboard) {
        guard !preview, ready, !waitingToQuit else { return }
        invalidateCaptures()
        let request = UUID(); recordingRequest = request
        // Enabling waits for durable consent; disabling stops reads immediately.
        requestedRecording = false
        requestAccessOnNextCopy = false
        unsavedCapture = false
        lastChangeCount = pasteboard.changeCount
        if !enabled { pauseDefaults?.set(true, forKey: Self.pauseKey) }
        edit(completion: { saved in
            guard self.recordingRequest == request else { return }
            if saved {
                self.pauseDefaults?.removeObject(forKey: Self.pauseKey)
                self.pausePending = false
            } else if !enabled { self.pausePending = true }
            self.requestedRecording = saved ? nil : false
            if saved && enabled {
                // A pending permission prompt belongs to the next NEW copy.
                // Never force-read content left on the board during a pause.
                self.requestAccessOnNextCopy = true
                self.poll(pasteboard: pasteboard)
            }
        }) { try $0.setRecording(enabled) }
    }
    func poll(userInitiated: Bool = false, pasteboard: NSPasteboard = .general) {
        guard !preview, ready, !waitingToQuit, isRecording || userInitiated,
              observesSystemClipboard || pasteboard.name != .general else { return }
        let pb = pasteboard
        if #available(macOS 15.4, *) {
            let denied = pb.accessBehavior == .alwaysDeny
            if permissionDenied != denied {
                permissionDenied = denied
                if denied { invalidateCaptures() }
            }
            if denied {
                requestAccessOnNextCopy = false
                lastChangeCount = pb.changeCount
                return
            }
            if !userInitiated && !requestAccessOnNextCopy && pb.accessBehavior != .alwaysAllow {
                if clipboardAccess == .allowed { invalidateCaptures() }
                lastChangeCount = pb.changeCount
                return
            }
        }
        guard userInitiated || pb.changeCount != lastChangeCount else { return }
        requestAccessOnNextCopy = false
        lastChangeCount = pb.changeCount
        // NSURL writers carry sandbox extensions and cannot safely have an
        // extra representation appended. Track our writes without altering them.
        guard ownWriteCounts[pb.name] != pb.changeCount else { return }
        guard let items = pb.pasteboardItems, !items.isEmpty else { return }
        let types = items.flatMap { $0.types.map(\.rawValue) }
        guard !ClipboardPrivacy.shouldIgnore(types) else { return }
        let change = lastChangeCount
        let epoch = recordingRequest
        let event = UUID()
        latestCapture = event
        let source = NSWorkspace.shared.frontmostApplication?.localizedName ?? "macOS"
        // Reading NSURL objects consumes the pasteboard's sandbox extensions;
        // reading file-URL strings alone does not provide persistent file access.
        let fileURLs = types.contains(NSPasteboard.PasteboardType.fileURL.rawValue)
            ? (pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []) : []
        let activeScopes = fileURLs.filter { $0.startAccessingSecurityScopedResource() }
        defer { activeScopes.forEach { $0.stopAccessingSecurityScopedResource() } }
        do {
            if let input = try Self.captureInput(items, source: source) {
                guard pb.changeCount == change, epoch == recordingRequest else { return }
                saveCapture(input, board: pb, change: change, epoch: epoch, event: event)
            }
        } catch { unsavedCapture = true; message = L(error.localizedDescription) }
    }
    private func saveCapture(_ input: CaptureInput, board: NSPasteboard, change: Int, epoch: UUID, event: UUID, retry: Bool = true) {
        let session = captureSession
        guard pendingCaptureBytes + input.bytes <= LibraryStore.storageLimit else {
            unsavedCapture = true
            message = L("上一条未保存")
            return
        }
        pendingCaptureBytes += input.bytes
        edit(recordedClipboard: true, onFailure: { [weak self] error in
            guard let self, self.recordingRequest == epoch, self.latestCapture == event else { return }
            if error is CancellationError { return }
            self.unsavedCapture = true
            let recoverable: Bool
            switch error {
            // A retry is still subject to the original byte-for-byte check.
            // Never rebase a capture onto a different database.
            case LibraryError.changed, is CocoaError, is POSIXError: recoverable = true
            default: recoverable = false
            }
            guard retry, recoverable, self.isRecording, board.changeCount == change else {
                self.message = L(error.localizedDescription)
                return
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak self] in
                guard let self, self.isRecording, self.recordingRequest == epoch,
                      self.latestCapture == event, board.changeCount == change else { return }
                if #available(macOS 15.4, *), board.accessBehavior != .alwaysAllow { return }
                self.saveCapture(input, board: board, change: change, epoch: epoch, event: event, retry: false)
            }
        }, completion: { saved in
            self.pendingCaptureBytes -= input.bytes
            if saved, self.latestCapture == event, self.unsavedCapture { self.unsavedCapture = false }
        }) { store in
            guard !session.isCancelled, let clip = try Self.makeClip(input) else { throw CancellationError() }
            try store.ingest(clip, cancelled: { session.isCancelled })
        }
    }
    static func capture(_ items: [NSPasteboardItem], source: String) throws -> Clip? {
        try captureInput(items, source: source).flatMap { try makeClip($0) }
    }

    private struct CaptureInput: Sendable {
        let items: [[Representation]]
        let files: [URL]
        let bookmarks: [Data]
        let source: String
        let bytes: Int
    }
    // Copy native data and resolve sandbox grants on the pasteboard thread.
    // Only immutable values cross to the serial conversion/storage worker.
    private static func captureInput(_ items: [NSPasteboardItem], source: String) throws -> CaptureInput? {
        let supported: [NSPasteboard.PasteboardType] = [.string, .rtf, .html, .png, .tiff, .fileURL, .URL]
        var total = 0
        let representations: [[Representation]] = try items.compactMap { item in
            let reps = try supported.compactMap { type -> Representation? in
                // Prefer an existing PNG and avoid storing an uncompressed TIFF
                // alongside it. Normalize TIFF-only image data losslessly to PNG.
                if type == .tiff && item.types.contains(.png) { return nil }
                guard item.types.contains(type), let original = item.data(forType: type) else { return nil }
                total += original.count
                guard total <= LibraryStore.storageLimit else { throw LibraryError.oversized }
                return Representation(type.rawValue, original)
            }
            return reps.isEmpty ? nil : reps
        }
        guard !representations.isEmpty else { return nil }
        let files = items.compactMap { $0.string(forType: .fileURL) }.compactMap(URL.init(string:))
        let bookmarks = files.compactMap { try? $0.bookmarkData(options: [.withSecurityScope, .securityScopeAllowOnlyReadAccess], includingResourceValuesForKeys: [.fileResourceIdentifierKey, .volumeIdentifierKey], relativeTo: nil) }
        return CaptureInput(items: representations, files: files, bookmarks: bookmarks, source: source, bytes: total)
    }

    nonisolated private static func makeClip(_ input: CaptureInput) throws -> Clip? {
        var total = 0
        let files = input.files, bookmarks = input.bookmarks, source = input.source
        let representations = try input.items.map { item in
            try item.map { rep in
                var normalized = rep
                if rep.type == "public.tiff",
                   let image = CGImageSourceCreateWithData(rep.data as CFData, nil),
                   let properties = CGImageSourceCopyPropertiesAtIndex(image, 0, nil) as? [CFString: Any],
                   let width = properties[kCGImagePropertyPixelWidth] as? Int,
                   let height = properties[kCGImagePropertyPixelHeight] as? Int {
                    guard width > 0, height > 0, width <= LibraryStore.storageLimit / height else { throw LibraryError.oversized }
                    if let bitmap = NSBitmapImageRep(data: rep.data),
                       let png = bitmap.representation(using: .png, properties: [:]) {
                        normalized = Representation("public.png", png)
                    }
                }
                total += normalized.data.count
                guard total <= LibraryStore.itemLimit else { throw LibraryError.oversized }
                return normalized
            }
        }
        if !files.isEmpty {
            return Clip(kind: .file, title: files.map(\.lastPathComponent).joined(separator: ", "),
                        text: files.map(\.path).joined(separator: "\n"), source: source,
                        items: representations, bookmarks: bookmarks)
        }
        // Derive each item's readable text in order. Using only the first RTF
        // item silently drops the rest when previewing or copying as plain text.
        let hasPlainText = representations.contains { $0.contains { $0.type == "public.utf8-plain-text" && !$0.data.isEmpty } }
        let hasImage = representations.flatMap { $0 }.contains { [NSPasteboard.PasteboardType.png.rawValue, NSPasteboard.PasteboardType.tiff.rawValue].contains($0.type) }
        let text = readableText(representations)
        if !text.isEmpty && (hasPlainText || !hasImage) {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            // Foundation percent-encodes spaces in a URL path. A URL followed
            // by a note or another URL belongs in the text category.
            let isLink = trimmed.rangeOfCharacter(from: .whitespacesAndNewlines) == nil && (URL(string: trimmed).map {
                ["https", "http"].contains($0.scheme?.lowercased() ?? "") && $0.host != nil
            } ?? false)
            let nativeURL = representations.count == 1 && !hasPlainText && representations[0].contains { $0.type == NSPasteboard.PasteboardType.URL.rawValue }
            return Clip(kind: isLink || nativeURL ? .link : .text, title: String(text.prefix(120)), text: text, source: source, items: representations)
        }
        if representations.flatMap({ $0 }).contains(where: { [NSPasteboard.PasteboardType.png.rawValue, NSPasteboard.PasteboardType.tiff.rawValue].contains($0.type) }) {
            return Clip(kind: .image, title: "", text: "", source: source, items: representations)
        }
        return nil
    }
    nonisolated static func readableText(_ items: [[Representation]]) -> String {
        items.compactMap { item -> String? in
            let plain = item.first(where: { $0.type == NSPasteboard.PasteboardType.string.rawValue })
                .flatMap { String(data: $0.data, encoding: .utf8) }
            if let plain, !plain.isEmpty { return plain }
            var emptyText = plain
            if let rich = item.first(where: { $0.type == NSPasteboard.PasteboardType.rtf.rawValue }),
               let attributed = try? NSAttributedString(data: rich.data, options: [.documentType: NSAttributedString.DocumentType.rtf], documentAttributes: nil) {
                if !attributed.string.isEmpty { return attributed.string }
                emptyText = ""
            }
            if let html = item.first(where: { $0.type == NSPasteboard.PasteboardType.html.rawValue }),
               let text = ClipboardHTML.readableText(html.data) {
                if !text.isEmpty { return text }
                emptyText = ""
            }
            if let url = item.first(where: { $0.type == NSPasteboard.PasteboardType.URL.rawValue }) { return String(data: url.data, encoding: .utf8) }
            return emptyText
        }.joined(separator: "\n")
    }
    // Older captures may have cached only the first RTF or URL item's readable text.
    // Recover from retained originals in memory; never rewrite the user's file on launch.
    nonisolated static func needsReadableTextRepair(_ clip: Clip) -> Bool {
        guard [.text, .link].contains(clip.kind) else { return false }
        return clip.items.contains { item in
            guard !item.contains(where: { $0.type == NSPasteboard.PasteboardType.string.rawValue && !$0.data.isEmpty }) else { return false }
            return item.contains { $0.type == NSPasteboard.PasteboardType.html.rawValue }
                || (clip.items.count > 1 && item.contains { [NSPasteboard.PasteboardType.rtf.rawValue, NSPasteboard.PasteboardType.URL.rawValue].contains($0.type) })
        }
    }
    nonisolated static func restoringReadableText(_ clip: Clip) -> Clip {
        guard needsReadableTextRepair(clip) else { return clip }
        var repaired = clip
        repaired.text = readableText(clip.items)
        return repaired
    }
    private func restoringReadableText(_ snapshot: LibrarySnapshot) -> LibrarySnapshot {
        let retained = Set(snapshot.clips.filter { Self.needsReadableTextRepair($0) }.map(\.fingerprint))
        readableTextCache = readableTextCache.filter { retained.contains($0.key) }
        var repaired = snapshot
        for i in repaired.clips.indices where retained.contains(repaired.clips[i].fingerprint) {
            let key = repaired.clips[i].fingerprint
            let text = readableTextCache[key] ?? Self.readableText(repaired.clips[i].items)
            readableTextCache[key] = text; repaired.clips[i].text = text
        }
        return repaired
    }
    func copy(_ clip: Clip, mode: CopyMode = .original, pasteboard: NSPasteboard = .general) {
        guard !preview, !suppressReorderClick else { return }
        let clip = Self.restoringReadableText(clip)
        let pb = pasteboard
        var access: [URL] = []
        defer { access.forEach { $0.stopAccessingSecurityScopedResource() } }
        let output: [NSPasteboardWriting]
        var fileCount = 0
        var refreshedBookmarks: [Data]?
        func makeItem(_ representations: [Representation]) -> NSPasteboardItem {
            let item = NSPasteboardItem()
            for rep in representations { item.setData(rep.data, forType: .init(rep.type)) }
            return item
        }
        if clip.kind == .file {
            let files = clip.items.flatMap { $0 }.filter { $0.type == NSPasteboard.PasteboardType.fileURL.rawValue }
            var urls: [URL] = []
            var renewed: [Data] = []
            for (index, bookmark) in clip.bookmarks.enumerated() {
                var stale = false
                if let url = try? URL(resolvingBookmarkData: bookmark, options: [.withSecurityScope, .withoutUI], relativeTo: nil, bookmarkDataIsStale: &stale) {
                    if url.startAccessingSecurityScopedResource() { access.append(url) }
                    let keys: Set<URLResourceKey> = [.fileResourceIdentifierKey, .volumeIdentifierKey]
                    let stored = URL.resourceValues(forKeys: keys, fromBookmarkData: bookmark)
                    let current = try? url.resourceValues(forKeys: keys)
                    let identity = stored?.fileResourceIdentifier as? NSObject
                    let hasIdentity = identity != nil && !(identity is NSNull)
                    let sameIdentity = hasIdentity && identity!.isEqual(current?.fileResourceIdentifier)
                        && (stored?.volumeIdentifier as? NSObject)?.isEqual(current?.volumeIdentifier) == true
                    let original = index < files.count ? String(data: files[index].data, encoding: .utf8).flatMap(URL.init(string:)) : nil
                    // Bookmark resolution prefers the old path if it has been
                    // reused. Never silently substitute that different file.
                    // Legacy stale grants lack IDs: an unchanged resolved path
                    // is ambiguous and needs the existing re-selection flow.
                    if (hasIdentity && !sameIdentity) || (!hasIdentity && stale && url.standardizedFileURL == original?.standardizedFileURL) {
                        message = L("文件引用已变化或访问授权已失效，请通过“重新选择文件”确认当前文件。")
                        return
                    }
                    urls.append(url)
                    // A stale bookmark can still resolve a renamed/moved file.
                    // Use that result and renew its grant while access is active.
                    renewed.append(stale || !hasIdentity ? ((try? url.bookmarkData(options: [.withSecurityScope, .securityScopeAllowOnlyReadAccess], includingResourceValuesForKeys: keys, relativeTo: nil)) ?? bookmark) : bookmark)
                }
            }
            if clip.bookmarks.isEmpty {
                urls = files.compactMap { String(data: $0.data, encoding: .utf8) }.compactMap(URL.init(string:))
            } else if urls.count == files.count && renewed != clip.bookmarks {
                refreshedBookmarks = renewed
            }
            guard urls.count == files.count, !urls.isEmpty,
                  urls.allSatisfy({ $0.isFileURL && FileManager.default.isReadableFile(atPath: $0.path) }) else {
                message = L("文件引用已变化或访问授权已失效，请通过“重新选择文件”确认当前文件。")
                return
            }
            fileCount = urls.count
            var resolved = urls.makeIterator()
            output = clip.items.flatMap { representations -> [NSPasteboardWriting] in
                let references = representations.filter { $0.type == NSPasteboard.PasteboardType.fileURL.rawValue }
                if references.isEmpty { return [makeItem(representations)] }
                // NSURL transfers file access to the recipient. Keep separate
                // non-file items in the same order as the captured selection.
                return references.compactMap { _ in resolved.next().map { $0 as NSURL } }
            }
        } else if (mode != .original || state.preferences.plainText) && !clip.text.isEmpty {
            let item = NSPasteboardItem(); item.setString(mode.transform(clip.text), forType: .string); output = [item]
        } else {
            output = clip.items.map(makeItem)
        }
        guard !output.isEmpty else { return }
        (output[0] as? NSPasteboardItem)?.setString("SparkleCopy", forType: .init("com.sparklecopy.own"))
        if testing && pb == .general && originalClipboard == nil {
            originalClipboard = (pb.pasteboardItems ?? []).map { item in item.types.compactMap { type in item.data(forType: type).map { Representation(type.rawValue, $0) } } }
        }
        pb.clearContents()
        guard pb.writeObjects(output) else { message = L("拷贝失败，请重试。"); return }
        if let refreshedBookmarks, state.clips.contains(where: { $0.id == clip.id }) {
            edit { store in try store.transaction { state in
                // A pending re-selection/edit must retain its newer grants.
                if let index = state.clips.firstIndex(where: { $0.id == clip.id }), state.clips[index].bookmarks == clip.bookmarks {
                    state.clips[index].bookmarks = refreshedBookmarks
                }
            } }
        }
        if testing { print("QA_COPY fileCount=\(fileCount) types=\(pb.types?.map(\.rawValue) ?? [])"); fflush(stdout) }
        finishCopy(to: pb, clipID: clip.id)
    }
    @discardableResult
    func copySelection(_ selection: NSAttributedString, pasteboard pb: NSPasteboard = .general) -> Bool {
        guard !preview, !suppressReorderClick, selection.length > 0 else { return false }
        let item = NSPasteboardItem()
        item.setString(selection.string, forType: .string)
        if !state.preferences.plainText,
           let rtf = try? selection.data(from: NSRange(location: 0, length: selection.length),
                                         documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf]) {
            item.setData(rtf, forType: .rtf)
        }
        item.setString("SparkleCopy", forType: .init("com.sparklecopy.own"))
        if testing && pb == .general && originalClipboard == nil {
            originalClipboard = (pb.pasteboardItems ?? []).map { item in item.types.compactMap { type in item.data(forType: type).map { Representation(type.rawValue, $0) } } }
        }
        pb.clearContents()
        guard pb.writeObjects([item]) else { message = L("拷贝失败，请重试。"); return false }
        // Partial copies are our own writes, just like whole-record copies.
        // They must not add, reorder or otherwise mutate history.
        finishCopy(to: pb)
        return true
    }
    private func finishCopy(to pb: NSPasteboard, clipID: UUID? = nil) {
        copiedClipID = clipID
        ownWriteCounts[pb.name] = pb.changeCount
        if pb == .general { lastChangeCount = pb.changeCount; lastOwnWriteCount = pb.changeCount }
        noticeID = UUID(); let currentNoticeID = noticeID
        notice = L("已拷贝，按 ⌘V 粘贴")
        if state.preferences.closeAfterCopy { onCopy?() }
        Task { @MainActor in try? await Task.sleep(for: .seconds(3)); if self.noticeID == currentNoticeID { self.notice = "" } }
    }
    func toggleFavorite(_ id: UUID) {
        edit { store in try store.transaction { state in
            guard let index = state.clips.firstIndex(where: { $0.id == id }) else { throw LibraryError.missing }
            let remembered = state.clips[index].favoriteGroup
            if !state.clips[index].favorite, !remembered.isEmpty, !state.favoriteGroups.contains(remembered) {
                // Earlier imports could retain a group spelling from the other library.
                state.clips[index].favoriteGroup = state.favoriteGroups.first {
                    $0.localizedCaseInsensitiveCompare(remembered) == .orderedSame
                } ?? ""
            }
            state.clips[index].favorite.toggle()
        } }
    }
    func createGroup(_ name: String, scope: GroupScope, completion: ((Bool) -> Void)? = nil) {
        edit(completion: completion) { store in try store.transaction { try $0.createGroup(name, scope: scope) } }
    }
    func deleteGroup(_ name: String, scope: GroupScope, completion: ((Bool) -> Void)? = nil) {
        edit(completion: completion) { store in try store.transaction { $0.deleteGroup(name, scope: scope) } }
    }
    func renameGroup(_ old: String, to name: String, scope: GroupScope, completion: ((Bool) -> Void)? = nil) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines).precomposedStringWithCanonicalMapping
        edit(willPublish: { [weak self] _ in self?.groupRenamed.send(GroupRename(scope: scope, old: old, name: name)) }, completion: completion) {
            store in try store.transaction { try $0.renameGroup(old, to: name, scope: scope) }
        }
    }
    func reorderGroup(_ name: String, relativeTo target: String, after: Bool, scope: GroupScope) {
        edit { store in try store.transaction { try $0.reorderGroup(name, relativeTo: target, after: after, scope: scope) } }
    }
    func move(_ ids: Set<UUID>, to group: String, scope: GroupScope, completion: ((Bool) -> Void)? = nil) {
        edit(completion: completion) { store in try store.transaction { try $0.move(ids, to: group, scope: scope) } }
    }
    func remove(_ ids: Set<UUID>, scope: GroupScope, completion: ((Bool) -> Void)? = nil) {
        edit(completion: completion) { store in try store.transaction { try $0.remove(ids, scope: scope) } }
    }
    func move(_ id: UUID, to group: String, scope: GroupScope) {
        edit { store in try store.transaction { try $0.move(id, to: group, scope: scope) } }
    }
    var shortcutHint: String {
        if shortcutFailed && ["shiftCommandV", "optionCommandV", "controlOptionV"].contains(state.preferences.shortcut) {
            return L("快捷键被占用，请选择其他组合。")
        }
        switch state.preferences.shortcut {
        case "doubleCommand": return L(!modifierAccess ? "双击 Command · 待授权" : shortcutFailed ? "双击 Command · 未就绪" : "双击 Command 呼出")
        case "doubleOption": return L(!modifierAccess ? "双击 Option · 待授权" : shortcutFailed ? "双击 Option · 未就绪" : "双击 Option 呼出")
        case "shiftCommandV": return "⇧⌘V " + L("呼出")
        case "optionCommandV": return "⌥⌘V " + L("呼出")
        case "controlOptionV": return "⌃⌥V " + L("呼出")
        default: return L("呼出快捷键已关闭")
        }
    }
    func remove(_ id: UUID) { edit { try $0.remove(id) } }
    func clearClipboardHistory() {
        edit(completion: { saved in
            if saved { self.imageCache.removeAllObjects() }
        }) { try $0.clearClipboardHistory() }
    }
    func savePhrase(id: UUID? = nil, title: String, text: String, group: String, completion: ((Bool) -> Void)? = nil) {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { completion?(false); return }
        var phrase = Clip(kind: .text, title: title.isEmpty ? String(text.prefix(80)) : title, text: text,
                          source: "SparkleCopy", items: [[Representation(NSPasteboard.PasteboardType.string.rawValue, Data(text.utf8))]])
        phrase.isPhrase = true; phrase.group = group.trimmingCharacters(in: .whitespacesAndNewlines).precomposedStringWithCanonicalMapping
        edit(completion: completion) { store in try store.transaction { state in
            guard phrase.group.isEmpty || state.phraseGroups.contains(phrase.group) else { throw GroupError.missing }
            if let id {
                guard let i = state.clips.firstIndex(where: { $0.id == id && $0.isPhrase }) else { throw LibraryError.missing }
                phrase.id = id; phrase.createdAt = state.clips[i].createdAt; phrase.favorite = state.clips[i].favorite; phrase.favoriteGroup = state.clips[i].favoriteGroup
                if Self.restoringReadableText(state.clips[i]).text == text { phrase.items = state.clips[i].items; phrase.kind = state.clips[i].kind; phrase.fingerprint = state.clips[i].fingerprint }
                state.clips[i] = phrase
            } else { state.clips.insert(phrase, at: 0) }
        } }
    }
    func updatePhraseMetadata(_ id: UUID, title: String, group: String, completion: ((Bool) -> Void)? = nil) {
        edit(completion: completion) { store in try store.transaction { state in
            guard let i = state.clips.firstIndex(where: { $0.id == id && $0.isPhrase }) else { throw LibraryError.missing }
            state.clips[i].title = title
            let name = group.trimmingCharacters(in: .whitespacesAndNewlines).precomposedStringWithCanonicalMapping
            guard name.isEmpty || state.phraseGroups.contains(name) else { throw GroupError.missing }
            state.clips[i].group = name
        } }
    }
    func convertToPhrase(_ clip: Clip) {
        var phrase = clip; phrase.id = UUID(); phrase.isPhrase = true; phrase.favorite = false; phrase.favoriteGroup = ""; phrase.source = "SparkleCopy"
        edit { store in try store.transaction { $0.clips.insert(phrase, at: 0) } }
    }
    func addFile(replacing id: UUID? = nil, group: String = "") {
        let panel = NSOpenPanel(); panel.canChooseFiles = true; panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        let completion: (NSApplication.ModalResponse) -> Void = { response in
            guard response == .OK else { return }
            Task { @MainActor in
                let items = panel.urls.map { url in let item = NSPasteboardItem(); item.setString(url.absoluteString, forType: .fileURL); return item }
                do {
                    guard let clip = try Self.capture(items, source: "SparkleCopy") else { return }
                    self.saveFileClip(clip, replacing: id, group: group)
                } catch { self.message = L(error.localizedDescription) }
            }
        }
        if let host = presentationWindow {
            NSApp.activate(); host.makeKeyAndOrderFront(nil)
            panel.beginSheetModal(for: host, completionHandler: completion)
        } else {
            NSApp.activate(); panel.begin(completionHandler: completion)
        }
        if testing { print("QA_FILE_PICKER_PRESENTED visible=\(panel.isVisible)"); fflush(stdout) }
    }
    func saveFileClip(_ captured: Clip, replacing id: UUID? = nil, group: String = "", completion: ((Bool) -> Void)? = nil) {
        var clip = captured
        clip.isPhrase = true; clip.group = group
        edit(completion: completion) { store in try store.transaction { state in
            if let id {
                guard let idx = state.clips.firstIndex(where: { $0.id == id }) else { throw LibraryError.missing }
                let previous = state.clips[idx]
                let defaultTitle = previous.items.flatMap { $0 }.filter { $0.type == NSPasteboard.PasteboardType.fileURL.rawValue }
                    .compactMap { String(data: $0.data, encoding: .utf8) }.compactMap(URL.init(string:)).map(\.lastPathComponent).joined(separator: ", ")
                if previous.title != defaultTitle { clip.title = previous.title }
                clip.id = id; clip.createdAt = previous.createdAt; clip.isPhrase = previous.isPhrase
                clip.favorite = previous.favorite; clip.group = previous.group; clip.favoriteGroup = previous.favoriteGroup
                state.clips[idx] = clip
            } else {
                guard group.isEmpty || state.phraseGroups.contains(group) else { throw GroupError.missing }
                state.clips.insert(clip, at: 0)
            }
        } }
    }
    func cachedPreview(for clip: Clip) -> ClipImagePreview? {
        imageCache.object(forKey: clip.fingerprint as NSString)
    }
    func loadThumbnail(for clip: Clip) async -> ClipImagePreview? {
        if let cached = cachedPreview(for: clip) { return cached }
        let decoded = await withCheckedContinuation { continuation in
            thumbnailQueue.async {
                continuation.resume(returning: Self.decodeThumbnail(clip))
            }
        }
        guard !Task.isCancelled else { return nil }
        return cacheThumbnail(decoded, for: clip)
    }
    // Synchronous entry point for deterministic preview fixtures and checks only.
    func imagePreview(for clip: Clip) -> ClipImagePreview? {
        cachedPreview(for: clip) ?? cacheThumbnail(Self.decodeThumbnail(clip), for: clip)
    }
    nonisolated private static func decodeThumbnail(_ clip: Clip) -> (CGImage, CGSize?)? {
        guard let rep = clip.items.flatMap({ $0 }).first(where: { [NSPasteboard.PasteboardType.png.rawValue, NSPasteboard.PasteboardType.tiff.rawValue].contains($0.type) }),
              let source = CGImageSourceCreateWithData(rep.data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
              let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 600,
                kCGImageSourceShouldCacheImmediately: true
              ] as CFDictionary) else { return nil }
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        let pixelSize: CGSize?
        if let width = properties?[kCGImagePropertyPixelWidth] as? Int,
           let height = properties?[kCGImagePropertyPixelHeight] as? Int, width > 0, height > 0 {
            let rotated = (5...8).contains(properties?[kCGImagePropertyOrientation] as? Int ?? 1)
            pixelSize = CGSize(width: rotated ? height : width, height: rotated ? width : height)
        } else { pixelSize = nil }
        return (cgImage, pixelSize)
    }
    private func cacheThumbnail(_ decoded: (CGImage, CGSize?)?, for clip: Clip) -> ClipImagePreview? {
        if let cached = cachedPreview(for: clip) { return cached }
        guard let (cgImage, pixelSize) = decoded else { return nil }
        let thumbnail = NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
        let preview = ClipImagePreview(thumbnail: thumbnail, pixelSize: pixelSize)
        imageCache.totalCostLimit = 24 * 1024 * 1024
        imageCache.setObject(preview, forKey: clip.fingerprint as NSString, cost: cgImage.bytesPerRow * cgImage.height)
        return preview
    }
    func refreshLoginStatus() {
        let enabled = SMAppService.mainApp.status == .enabled
        if loginEnabled != enabled { loginEnabled = enabled }
    }
    func setLogin(_ enabled: Bool) {
        guard !testing && !preview else { message = L("预览模式不会更改登录启动。"); return }
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            refreshLoginStatus()
            if SMAppService.mainApp.status == .requiresApproval { message = L("请在系统设置的登录项中允许 SparkleCopy。") }
        } catch { message = L(error.localizedDescription) }
    }
    static func previewState() -> LibrarySnapshot {
        var state = LibrarySnapshot()
        for (title, text, kind) in [
            ("让每一次拷贝，都有回响。", "把临时的灵感留住，让常用的话语触手可及。", ClipKind.text),
            ("Sparkle", "https://github.com/Tang1206cc/SparkleCopy", .link),
            ("项目笔记", "保持轻巧，专注手边的事。\n\n原生 macOS 体验 · 本地保存 · 随时取用", .text)
        ] {
            var clip = Clip(kind: kind, title: title, text: text, source: "预览示例", items: [[Representation(NSPasteboard.PasteboardType.string.rawValue, Data(text.utf8))]])
            clip.favorite = title == "项目笔记"; state.clips.append(clip)
        }
        if let tiff = SparkleTheme.icon.tiffRepresentation, let data = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
            state.clips.append(Clip(kind: .image, title: "", text: "", source: "预览示例", items: [[Representation(NSPasteboard.PasteboardType.png.rawValue, data)]]))
        }
        var phrase = Clip(kind: .text, title: "收到，谢谢", text: "收到，谢谢。我会查看后尽快回复。", source: "SparkleCopy", items: [[Representation(NSPasteboard.PasteboardType.string.rawValue, Data("收到，谢谢。我会查看后尽快回复。".utf8))]])
        phrase.isPhrase = true; phrase.group = "日常"; state.clips.append(phrase); state.phraseGroups = ["日常"]
        return state
    }
}

/// HTML fallback only: retain the original bytes for rich paste, derive searchable
/// text without WebKit, JavaScript, stylesheets, images, or external entity loads.
/// libxml's HTML parser handles fragments, malformed markup and named entities.
private enum ClipboardHTML {
    static func readableText(_ data: Data) -> String? {
        guard !data.isEmpty, data.count <= LibraryStore.itemLimit else { return nil }
        let options = Int32(HTML_PARSE_RECOVER.rawValue | HTML_PARSE_NONET.rawValue | HTML_PARSE_NOERROR.rawValue | HTML_PARSE_NOWARNING.rawValue)
        let document = data.withUnsafeBytes { buffer in
            htmlReadMemory(buffer.bindMemory(to: CChar.self).baseAddress, Int32(data.count), nil,
                           String(data: data, encoding: .utf8) == nil ? nil : "UTF-8", options)
        }
        guard let document else { return nil }
        defer { xmlFreeDoc(document) }
        let blocks: Set<String> = ["p", "div", "section", "article", "header", "footer", "blockquote", "li", "ul", "ol", "h1", "h2", "h3", "h4", "h5", "h6", "pre", "tr", "table", "hr"]
        let skipped: Set<String> = ["head", "script", "style", "noscript", "iframe", "object", "template"]
        var result = "", pendingSpace = false, pendingBlockBreak = false
        func blockBoundary() {
            pendingSpace = false
            pendingBlockBreak = !result.isEmpty && !result.hasSuffix("\n")
        }
        func flushBlockBreak() {
            if pendingBlockBreak { result.append("\n"); pendingBlockBreak = false }
        }
        func walk(_ first: xmlNodePtr?, preformatted: Bool = false) {
            var next = first
            while let node = next {
                next = node.pointee.next
                if node.pointee.type == XML_TEXT_NODE || node.pointee.type == XML_CDATA_SECTION_NODE {
                    if let content = node.pointee.content {
                        for scalar in String(cString: content).unicodeScalars {
                            if !preformatted && [9, 10, 12, 13, 32].contains(scalar.value) { pendingSpace = true }
                            else {
                                flushBlockBreak()
                                if pendingSpace && !result.isEmpty && !result.hasSuffix("\n") { result.append(" ") }
                                pendingSpace = false; result.unicodeScalars.append(scalar)
                            }
                        }
                    }
                } else if node.pointee.type == XML_ELEMENT_NODE, let name = node.pointee.name {
                    let tag = String(cString: name).lowercased()
                    guard !skipped.contains(tag), xmlHasProp(node, "hidden") == nil else { continue }
                    if tag == "br" {
                        flushBlockBreak(); result.append("\n"); pendingSpace = false
                        continue
                    }
                    if blocks.contains(tag) { blockBoundary() }
                    if tag == "td" || tag == "th" { pendingSpace = true }
                    walk(node.pointee.children, preformatted: preformatted || tag == "pre")
                    if blocks.contains(tag) { blockBoundary() }
                    if tag == "td" || tag == "th" { pendingSpace = true }
                }
            }
        }
        walk(xmlDocGetRootElement(document))
        return result
    }
}
