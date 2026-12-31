import AppKit
import SwiftUI
import UniformTypeIdentifiers
#if SWIFT_PACKAGE
import CopyCore
#endif

extension AppModel {
    private static let transferQueue = DispatchQueue(label: "com.sparklecopy.data-transfer", qos: .userInitiated)
    func reorder(_ id: UUID, relativeTo target: UUID, after: Bool, scope: GroupScope) {
        edit(completion: { saved in
            if self.testing { print("QA_REORDER scope=\(scope.rawValue) saved=\(saved) order=\(self.state.orderedClips(scope).map(\.id))"); fflush(stdout) }
        }) { store in try store.transaction { try $0.reorder(id, relativeTo: target, after: after, scope: scope) } }
    }
    func restoreDefaultOrder(_ scope: GroupScope) {
        clipDragCoordinator.cancel()
        edit { store in try store.transaction { $0.resetOrder(scope) } }
    }
    func exportData() {
        guard ready, !preview, !dataTransferBusy else { return }
        dataTransferPhase = .choosing
        let panel = NSSavePanel(); panel.allowedContentTypes = [.json]; panel.canCreateDirectories = true
        panel.message = L("明文 JSON 含文字、图片和文件路径，不含原文件、授权和设置。请保存在私密位置。")
        panel.nameFieldStringValue = "SparkleCopy-\(Date().formatted(Date.ISO8601FormatStyle(timeZone: .current).year().month().day().dateSeparator(.dash))).json"
        presentTransferPanel(panel) { response in
            guard response == .OK, let url = panel.url else { self.dataTransferPhase = .idle; return }
            self.exportData(to: url)
        }
    }
    func exportData(to url: URL, completion: ((Bool) -> Void)? = nil) {
        dataTransferPhase = .processing
        let finish: (Result<Void, Error>) -> Void = { result in
            self.dataTransferPhase = .idle
            switch result {
            case .success: self.message = L("数据导出完成。"); completion?(true)
            case .failure(let error): self.message = L(error.localizedDescription); completion?(false)
            }
        }
        readStore({ $0.exportPlan() }) { result in
            switch result {
            case .failure(let error): finish(.failure(error))
            case .success(let plan):
                Self.transferQueue.async {
                    let result = Result<Void, Error> {
                        let access = url.startAccessingSecurityScopedResource()
                        defer { if access { url.stopAccessingSecurityScopedResource() } }
                        try plan.write(to: url)
                    }
                    DispatchQueue.main.async { finish(result) }
                }
            }
        }
    }
    func importData() {
        guard ready, !preview, !dataTransferBusy else { return }
        dataTransferPhase = .choosing
        let panel = NSOpenPanel(); panel.allowedContentTypes = [.json]
        panel.canChooseDirectories = false; panel.allowsMultipleSelection = false
        presentTransferPanel(panel) { response in
            guard response == .OK, let url = panel.url else { self.dataTransferPhase = .idle; return }
            self.dataTransferPhase = .processing
            self.readArchive(from: url) { result in
                switch result {
                case .failure(let error): self.dataTransferPhase = .idle; self.message = L(error.localizedDescription)
                case .success(let archive): self.confirmImport(archive)
                }
            }
        }
    }
    func readArchive(from url: URL, completion: @escaping (Result<LibraryArchive, Error>) -> Void) {
        guard ready, !preview else { completion(.failure(LibraryError.missing)); return }
        Self.transferQueue.async {
            let result = Result<LibraryArchive, Error> {
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
                guard size <= LibraryArchive.sizeLimit else { throw ArchiveError.tooLarge }
                return try LibraryArchive.decode(Data(contentsOf: url, options: .mappedIfSafe))
            }
            DispatchQueue.main.async { completion(result) }
        }
    }
    func importData(_ archive: LibraryArchive, keepBoth: Bool = false, completion: ((Bool) -> Void)? = nil) {
        dataTransferPhase = .processing
        var committed: LibraryStore.MergeReport?
        edit(completion: { saved in
            self.dataTransferPhase = .idle
            if saved, let committed {
                self.message = L("数据导入完成，现有条目和设置已保留。") + "\n" + Self.summary(committed)
            }
            completion?(saved)
        }) { committed = try $0.merge(archive, keepBoth: keepBoth) }
    }

    static func summary(_ result: LibraryStore.MergeReport) -> String {
        var lines = ["\(L("新增")) \(result.added)   ·   \(L("相同")) \(result.identical)"]
        if result.conflicts > 0 {
            lines.append("\(L("版本冲突")) \(result.conflicts)   ·   \(L("另存副本")) \(result.copies)")
        }
        if result.fileReferences > 0 { lines.append("\(L("可能需重新授权的文件条目")) \(result.fileReferences)") }
        if result.atRisk > 0 {
            lines.append("\(L("下次新增时预计清理的历史条数")) \(result.atRisk)\n" + L("请先收藏要保留的内容。"))
        }
        return lines.joined(separator: "\n")
    }

    private func confirmImport(_ archive: LibraryArchive) {
        readStore({ store in
            let report = try store.previewMerge(archive)
            let copies = report.conflicts > 0 ? try store.previewMerge(archive, keepBoth: true) : nil
            return (report, copies)
        }) { result in
            switch result {
            case .failure(let error): self.dataTransferPhase = .idle; self.message = L(error.localizedDescription)
            case .success(let reports): self.showImportOptions(archive, reports.0, copies: reports.1)
            }
        }
    }
    private func showImportOptions(_ archive: LibraryArchive, _ report: LibraryStore.MergeReport,
                                   copies: LibraryStore.MergeReport?) {
        dataTransferPhase = .choosing
        let alert = NSAlert(); alert.messageText = L("合并导入数据？")
        let details = L("保留现有条目、分组和设置，重复内容不重复添加。导入条目保留原分组与排序；文件必要时需重新选择授权。")
        alert.informativeText = Self.summary(report) + "\n\n" + details
        alert.addButton(withTitle: L("导入数据")); alert.addButton(withTitle: L("取消"))
        if let copies {
            let option = L("同时另存冲突副本")
            alert.addButton(withTitle: option)
            alert.informativeText += "\n\n" + option + "\n" + Self.summary(copies)
        }
        let finish: (NSApplication.ModalResponse) -> Void = { response in
            if response == .alertFirstButtonReturn { self.importData(archive) }
            else if response == .alertThirdButtonReturn, copies != nil { self.importData(archive, keepBoth: true) }
            else { self.dataTransferPhase = .idle }
        }
        if let window = presentationWindow { alert.beginSheetModal(for: window, completionHandler: finish) }
        else { finish(alert.runModal()) }
    }
    /// Accessibility actions can invoke a button before its window becomes key.
    /// Keep choosers attached to the visible document window in that case, so a
    /// subsequent keyboard event cannot raise the main window over the chooser.
    var presentationWindow: NSWindow? {
        var host = NSApp.keyWindow ?? NSApp.mainWindow
        while let parent = host?.sheetParent { host = parent }
        if let host, host.isVisible, !(host is NSSavePanel) { return host }
        return NSApp.orderedWindows.first { $0.isVisible && ($0.canBecomeMain || $0 is ClipboardPanel) && !($0 is NSSavePanel) }
    }
    private func presentTransferPanel(_ panel: NSSavePanel, completion: @escaping (NSApplication.ModalResponse) -> Void) {
        if let window = presentationWindow {
            NSApp.activate(); window.makeKeyAndOrderFront(nil)
            panel.beginSheetModal(for: window, completionHandler: completion)
        }
        else { NSApp.activate(); panel.begin(completionHandler: completion) }
    }
}

struct DataTransferButtonStyle: ButtonStyle {
    var primary = false
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        Group {
            if primary {
                label(configuration).foregroundStyle(Color(nsColor: .textBackgroundColor))
                    .background(SparkleTheme.accent, in: RoundedRectangle(cornerRadius: 16))
            } else {
                label(configuration).foregroundStyle(SparkleTheme.accent)
                    .sparkleGlass()
                    .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(SparkleTheme.accent.opacity(0.16)))
            }
        }.opacity(enabled ? (configuration.isPressed ? 0.7 : 1) : 0.45)
    }
    private func label(_ configuration: Configuration) -> some View {
        configuration.label.font(.system(size: 13, weight: .semibold))
            .frame(maxWidth: .infinity).frame(height: 42).contentShape(Rectangle())
    }
}

/// App-local sorting: floating capsule, continuous insertion slots, and no
/// clipboard payload or library writes until the user releases a valid drop.
@MainActor final class ClipDragCoordinator {
    private weak var model: AppModel?
    private final class WeakRow {
        weak var view: ClipDragRow?
        init(_ view: ClipDragRow) { self.view = view }
    }
    private struct Source {
        let id: UUID, owner: UUID
        let scope: GroupScope
        let horizontal: Bool
        let groupName: String?
        weak var window: NSWindow?
        let start: NSPoint
        let anchor: NSPoint
        let size: NSSize
    }
    private var rows: [ObjectIdentifier: WeakRow] = [:]
    private var source: Source?
    private var cancelledGesture: (id: UUID, owner: UUID)?
    private var sourceRow: ClipDragRow?
    private var insertion: ReorderInsertion?
    private var marker: ClipInsertionLine?
    private var capsule: NSPanel?
    private var gestureID = UUID()
    private var monitor: Any?
    private var observer: NSObjectProtocol?
    private var scrollTimer: Timer?
    private var pointer = NSPoint.zero
    init(model: AppModel) {
        self.model = model
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown, .leftMouseUp]) { [weak self] event in
            guard let self else { return event }
            if event.type == .keyDown, event.keyCode == 53, self.source != nil { self.cancel(); return nil }
            if event.type == .leftMouseDown { self.cancel(); self.cancelledGesture = nil }
            // A lazy row can leave the viewport while scrolling. Finish from
            // the window's mouse-up even if SwiftUI dismantled that source row.
            if event.type == .leftMouseUp, self.source != nil {
                let point = event.locationInWindow, window = event.window, gestureID = self.gestureID
                DispatchQueue.main.async { [weak self, weak window] in
                    guard let self, self.gestureID == gestureID, self.source?.window === window else { return }
                    self.pointer = point; self.finish()
                }
            }
            return event
        }
        observer = NotificationCenter.default.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.cancel() }
        }
    }
    deinit {
        if let monitor { NSEvent.removeMonitor(monitor) }
        if let observer { NotificationCenter.default.removeObserver(observer) }
        scrollTimer?.invalidate()
    }
    func register(_ row: ClipDragRow) { rows[ObjectIdentifier(row)] = WeakRow(row) }
    func unregister(_ row: ClipDragRow) { rows.removeValue(forKey: ObjectIdentifier(row)) }
    func changed(id: UUID, owner: UUID, start: CGPoint, translation: CGSize) {
        if let cancelledGesture, cancelledGesture.id == id, cancelledGesture.owner == owner { return }
        if source == nil {
            guard model?.ready == true,
                  let row = rows.values.compactMap(\.view).first(where: { $0.id == id && $0.owner == owner }),
                  let window = row.window, window.attachedSheet == nil, NSApp.modalWindow == nil else { return }
            let frame = row.convert(row.bounds, to: nil)
            let eventPoint = mousePoint(in: window)
            let point = eventPoint.map { NSPoint(x: $0.x - translation.width, y: $0.y + translation.height) } ?? row.convert(start, to: nil)
            source = Source(id: id, owner: owner, scope: row.scope, horizontal: row.horizontal, groupName: row.groupName, window: window,
                            start: point, anchor: NSPoint(x: min(max(point.x - frame.minX, 0), frame.width), y: min(max(point.y - frame.minY, 0), frame.height)), size: frame.size)
            sourceRow = row
            gestureID = UUID()
            lift(row, frame: frame, window: window)
            row.isSource = true; model?.suppressReorderClick = true; NSCursor.closedHand.push()
            let timer = Timer(timeInterval: 1 / 60, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.autoscroll() }
            }
            scrollTimer = timer; RunLoop.main.add(timer, forMode: .common)
            if model?.testing == true { print("QA_DRAG_LIFT scope=\(row.scope.rawValue) id=\(id) capsule=\(capsule != nil)"); fflush(stdout) }
        }
        guard let source, source.id == id, source.owner == owner else { return }
        // A fixed window-space origin keeps the pointer accurate when the
        // scroll view moves the source cell underneath a stationary cursor.
        pointer = source.window.flatMap { mousePoint(in: $0) }
            ?? NSPoint(x: source.start.x + translation.width, y: source.start.y - translation.height)
        updateCapsule(); updateTarget()
    }
    func ended(id: UUID, owner: UUID, start: CGPoint, translation: CGSize) {
        if let cancelledGesture, cancelledGesture.id == id, cancelledGesture.owner == owner { self.cancelledGesture = nil; return }
        guard source?.id == id, source?.owner == owner else { return }
        changed(id: id, owner: owner, start: start, translation: translation); finish()
    }
    private func mousePoint(in window: NSWindow) -> NSPoint? {
        guard let event = NSApp.currentEvent, event.window === window,
              event.type == .leftMouseDragged || event.type == .leftMouseUp else { return nil }
        return event.locationInWindow
    }
    private func finish() {
        updateTarget()
        let source = source, destination = insertion
        let targetGroup = visibleRows().first { $0.0.id == destination?.target }?.0.groupName
        cancel(blockGesture: false)
        if let source, let destination {
            if let name = source.groupName, let targetGroup {
                model?.reorderGroup(name, relativeTo: targetGroup, after: destination.after, scope: source.scope)
            } else if source.groupName == nil {
                model?.reorder(source.id, relativeTo: destination.target, after: destination.after, scope: source.scope)
            }
        }
    }
    private func lift(_ row: ClipDragRow, frame: NSRect, window: NSWindow) {
        guard let host = window.contentView else { return }
        let rect = host.convert(frame, from: nil)
        guard let bitmap = host.bitmapImageRepForCachingDisplay(in: rect) else { return }
        host.cacheDisplay(in: rect, to: bitmap)
        let image = NSImage(size: frame.size); image.addRepresentation(bitmap)
        let view = NSImageView(frame: NSRect(origin: .zero, size: frame.size)); view.image = image
        view.imageScaling = .scaleAxesIndependently; view.wantsLayer = true
        view.layer?.cornerRadius = 8; view.layer?.masksToBounds = true
        view.layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
        view.layer?.borderWidth = 1; view.layer?.borderColor = NSColor(SparkleTheme.accent).withAlphaComponent(0.45).cgColor
        let panel = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false; panel.isOpaque = false; panel.backgroundColor = .clear
        panel.hasShadow = true; panel.ignoresMouseEvents = true; panel.hidesOnDeactivate = false
        panel.level = window.level; panel.alphaValue = 0.92; panel.contentView = view
        window.addChildWindow(panel, ordered: .above); capsule = panel
        let line = ClipInsertionLine(); host.addSubview(line, positioned: .above, relativeTo: nil); marker = line
    }
    private func updateCapsule() {
        guard let source, let window = source.window, let capsule else { return }
        let scale = 1.025
        let rect = NSRect(x: pointer.x - source.anchor.x * scale, y: pointer.y - source.anchor.y * scale,
                          width: source.size.width * scale, height: source.size.height * scale)
        capsule.setFrame(window.convertToScreen(rect), display: true)
    }
    private func visibleRows() -> [(ClipDragRow, NSRect)] {
        guard let source else { return [] }
        return rows.values.compactMap(\.view).compactMap { row in
            guard row.owner == source.owner, row.scope == source.scope, row.window === source.window,
                  !row.isHiddenOrHasHiddenAncestor, !row.visibleRect.isEmpty else { return nil }
            return (row, row.convert(row.bounds, to: nil))
        }
    }
    private func scrollView() -> NSScrollView? {
        sourceRow?.enclosingScrollView ?? visibleRows().compactMap { $0.0.enclosingScrollView }.first
    }
    private func viewport(_ visible: [(ClipDragRow, NSRect)]) -> NSRect? {
        if let clip = scrollView()?.contentView { return clip.convert(clip.bounds, to: nil) }
        // SwiftUI may host a short non-scrolling list without an NSScrollView.
        return visible.map(\.1).reduce(nil as NSRect?) { $0?.union($1) ?? $1 }?.insetBy(dx: 0, dy: -10)
    }
    private func updateTarget() {
        let previous = insertion
        insertion = nil; marker?.isHidden = true
        guard let source, let window = source.window, window.attachedSheet == nil, NSApp.modalWindow == nil else { return }
        let visible = visibleRows()
        guard let viewport = viewport(visible), viewport.contains(pointer) else { return }
        let frames = visible.map { row, frame in
            ReorderItemFrame(id: row.id, lower: source.horizontal ? frame.minX : -frame.maxY, upper: source.horizontal ? frame.maxX : -frame.minY)
        }
        guard let destination = ReorderInsertion.resolve(at: source.horizontal ? pointer.x : -pointer.y, frames: frames, excluding: source.id),
              let target = visible.first(where: { $0.0.id == destination.target }), let host = window.contentView else { return }
        insertion = destination
        let position = source.horizontal ? min(max(destination.position, viewport.minX + 2), viewport.maxX - 2)
            : min(max(-destination.position, viewport.minY + 2), viewport.maxY - 2)
        let line = source.horizontal ? NSRect(x: position - 1.5, y: max(target.1.minY, viewport.minY), width: 3, height: min(target.1.maxY, viewport.maxY) - max(target.1.minY, viewport.minY))
            : NSRect(x: max(target.1.minX, viewport.minX), y: position - 1.5, width: min(target.1.maxX, viewport.maxX) - max(target.1.minX, viewport.minX), height: 3)
        marker?.frame = host.convert(line, from: nil); marker?.isHidden = false
        if model?.testing == true, previous != destination {
            print("QA_DRAG_INSERT target=\(destination.target) after=\(destination.after) marker=\(line)"); fflush(stdout)
        }
    }
    private func autoscroll() {
        guard let source, let scroll = scrollView(), let document = scroll.documentView else { return }
        let clip = scroll.contentView, rect = clip.convert(clip.bounds, to: nil)
        guard source.horizontal ? (rect.minY...rect.maxY).contains(pointer.y) : (rect.minX...rect.maxX).contains(pointer.x) else { return }
        let axis = source.horizontal ? pointer.x : -pointer.y
        let lower = source.horizontal ? rect.minX : -rect.maxY, upper = source.horizontal ? rect.maxX : -rect.minY
        func speed(_ distance: Double) -> Double { min(9, max(0, 28 - distance) * 0.32) }
        let delta = axis < lower + 28 ? -speed(axis - lower) : axis > upper - 28 ? speed(upper - axis) : 0
        guard delta != 0 else { return }
        var origin = clip.bounds.origin
        if source.horizontal { origin.x = min(max(origin.x + delta, 0), max(0, document.bounds.width - clip.bounds.width)) }
        else { origin.y = min(max(origin.y + (document.isFlipped ? delta : -delta), 0), max(0, document.bounds.height - clip.bounds.height)) }
        if origin != clip.bounds.origin { clip.scroll(to: origin); scroll.reflectScrolledClipView(clip); updateTarget() }
    }
    func cancel(blockGesture: Bool = true) {
        scrollTimer?.invalidate(); scrollTimer = nil
        sourceRow?.isSource = false; marker?.removeFromSuperview(); marker = nil
        if let capsule { capsule.parent?.removeChildWindow(capsule); capsule.orderOut(nil); capsule.close() }; capsule = nil
        if blockGesture, let source { cancelledGesture = (source.id, source.owner) }
        if source != nil { NSCursor.pop() }
        source = nil; sourceRow = nil; insertion = nil
        if let model, model.suppressReorderClick {
            DispatchQueue.main.async { [weak self, weak model] in if self?.source == nil { model?.suppressReorderClick = false } }
        }
    }
    var auditPresentation: (lifted: Bool, marker: NSRect?, target: UUID?, after: Bool?, image: NSImage?) {
        (capsule != nil, marker?.isHidden == false ? marker?.frame : nil, insertion?.target, insertion?.after,
         (capsule?.contentView as? NSImageView)?.image)
    }
    var auditRows: [ClipDragRow] { rows.values.compactMap(\.view).filter { !$0.visibleRect.isEmpty && !$0.isHiddenOrHasHiddenAncestor } }
}

@MainActor private final class ClipInsertionLine: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func draw(_ dirtyRect: NSRect) {
        NSColor(SparkleTheme.accent).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 1.5, yRadius: 1.5).fill()
    }
}
@MainActor final class ClipDragRow: NSView {
    var id = UUID(), owner = UUID()
    var scope = GroupScope.phrases
    var horizontal = false
    var groupName: String?
    weak var coordinator: ClipDragCoordinator?
    var isSource = false { didSet { needsDisplay = true } }
    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func draw(_ dirtyRect: NSRect) {
        if isSource {
            NSColor(SparkleTheme.accent).withAlphaComponent(0.08).setFill()
            NSBezierPath(roundedRect: bounds, xRadius: 8, yRadius: 8).fill()
        }
    }
}

private struct ClipDragOverlay: NSViewRepresentable {
    let model: AppModel
    let id: UUID, owner: UUID
    let scope: GroupScope
    let horizontal: Bool
    let groupName: String?
    func makeNSView(context: Context) -> ClipDragRow {
        let view = ClipDragRow(); view.coordinator = model.clipDragCoordinator
        updateNSView(view, context: context); model.clipDragCoordinator.register(view); return view
    }
    func updateNSView(_ view: ClipDragRow, context: Context) {
        view.id = id; view.owner = owner; view.scope = scope; view.horizontal = horizontal; view.groupName = groupName
    }
    static func dismantleNSView(_ view: ClipDragRow, coordinator: ()) { view.coordinator?.unregister(view) }
}

struct ClipReordering: ViewModifier {
    let model: AppModel
    let id: UUID
    let scope: GroupScope?
    let owner: UUID
    var horizontal = false
    var groupName: String? = nil
    @ViewBuilder func body(content: Content) -> some View {
        if let scope, !model.preview {
            content.overlay { ClipDragOverlay(model: model, id: id, owner: owner, scope: scope, horizontal: horizontal, groupName: groupName).allowsHitTesting(false) }
                .simultaneousGesture(DragGesture(minimumDistance: 3)
                    .onChanged { model.clipDragCoordinator.changed(id: id, owner: owner, start: $0.startLocation, translation: $0.translation) }
                    .onEnded { model.clipDragCoordinator.ended(id: id, owner: owner, start: $0.startLocation, translation: $0.translation) })
        } else { content }
    }
}
