import AppKit
import SwiftUI
import Carbon
#if SWIFT_PACKAGE
import CopyCore
#endif
import CryptoKit

private let hotkeySignature: OSType = 0x53435059
final class ClipboardWindow: NSWindow {
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if LibraryKeyboard.performCopy(in: self, event: event) { return true }
        return super.performKeyEquivalent(with: event)
    }
}
final class ClipboardPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if LibraryKeyboard.performCopy(in: self, event: event) { return true }
        return super.performKeyEquivalent(with: event)
    }
    override func sendEvent(_ event: NSEvent) {
        let point = event.locationInWindow
        let side = max(0, (frame.width - 270) / 2)
        let emptyTop = point.y >= frame.height - 36 && (point.x < side || (point.x > frame.width - side && point.x < frame.width - 43))
        if event.type == .leftMouseDown, attachedSheet == nil, emptyTop {
            // Window Server handles display scaling and motion without per-event
            // frame changes on the application's main thread.
            performDrag(with: event)
            if ProcessInfo.processInfo.arguments.contains("--ui-test") { print("QA_NATIVE_PANEL_DRAG"); fflush(stdout) }
            return
        }
        super.sendEvent(event)
    }
}
@MainActor final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSPopoverDelegate {
    let model: AppModel
    override convenience init() {
        self.init(model: AppModel(preview: ProcessInfo.processInfo.arguments.contains("--preview"), testing: ProcessInfo.processInfo.arguments.contains("--ui-test")))
    }
    init(model: AppModel) { self.model = model; super.init() }
    var mainWindow: NSWindow?
    var quickPanel: ClipboardPanel?
    var panelOrigins: [Bool: NSPoint] = [:]
    var positioningPanel = false
    var activePanelLayout: Bool?
    var positionSaveWork: DispatchWorkItem?
    var statusItem: NSStatusItem?
    var statusPopover: NSPopover?
    var statusOutsideMonitor: Any?
    var statusLocalMonitor: Any?
    var hotkey: EventHotKeyRef?
    var handler: EventHandlerRef?
    var panelMenuItem: NSMenuItem?
    var previousApplication: NSRunningApplication?
    var localModifierMonitor: Any?
    var globalModifierMonitor: Any?
    var doubleTap = ModifierDoubleTap()
    private var quitAlert: NSAlert?
    private var quitTimer: Timer?
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        if model.testing && ProcessInfo.processInfo.arguments.contains("--ui-test-dark") { NSApp.appearance = NSAppearance(named: .darkAqua) }
        NotificationCenter.default.addObserver(self, selector: #selector(systemLanguageChanged), name: NSLocale.currentLocaleDidChangeNotification, object: nil)
        installMainMenu(); updateStatusItem()
        model.onCopy = { [weak self] in self?.doubleTap.reset(); self?.hideQuick(restoreFocus: true) }
        model.onShortcutChanged = { [weak self] in self?.installMainMenu(); self?.registerShortcut() }
        model.onLayoutChanged = { [weak self] in self?.savePanelPositions(); self?.positionPanel() }
        model.onMenuBarChanged = { [weak self] in self?.updateStatusItem() }
        registerShortcut(); showMain()
        if !model.preview && !model.testing { model.updates.start() }
    }
    func updateStatusItem() {
        guard model.state.preferences.showMenuBar else {
            statusPopover?.performClose(nil)
            if let statusItem { NSStatusBar.system.removeStatusItem(statusItem); self.statusItem = nil }
            return
        }
        guard statusItem == nil else { return }
        let item = NSStatusBar.system.statusItem(withLength: 28)
        if let button = item.button {
            button.image = MenuBarIcon.makeImage(); button.toolTip = "SparkleCopy"
            button.setAccessibilityLabel("SparkleCopy")
            button.target = self; button.action = #selector(statusClick); button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        statusItem = item
    }
    @objc func statusClick() {
        if model.testing { print("QA_STATUS_CLICK"); fflush(stdout) }
        guard let button = statusItem?.button else { return }
        if statusPopover?.isShown == true { statusPopover?.performClose(nil); return }
        if statusPopover == nil {
            let popover = NSPopover(); popover.behavior = .applicationDefined; popover.animates = false
            popover.delegate = self
            popover.contentViewController = NSHostingController(rootView: StatusMenuView(model: model,
                open: { [weak self] page in self?.showQuick(page: page) },
                openMain: { [weak self] in
                    guard let self else { return }
                    model.mainPage = .history
                    showMain()
                },
                quit: { NSApp.terminate(nil) }))
            popover.contentSize = NSSize(width: 232, height: 202); statusPopover = popover
        }
        statusPopover?.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        alignStatusPopover()
        statusPopover?.contentViewController?.view.window?.makeKeyAndOrderFront(nil)
        DispatchQueue.main.async { [weak self] in self?.alignStatusPopover() }
        if model.testing { print("QA_STATUS_SHOWN \(statusPopover?.isShown == true)"); fflush(stdout) }
    }
    func popoverDidShow(_ notification: Notification) { alignStatusPopover() }
    func alignStatusPopover() {
        guard let popover = statusPopover, popover.isShown, let button = statusItem?.button,
              let anchorWindow = button.window, let window = popover.contentViewController?.view.window,
              let screen = anchorWindow.screen else { return }
        let anchor = anchorWindow.convertToScreen(button.convert(button.bounds, to: nil))
        let visible = screen.visibleFrame, size = window.frame.size
        let x = min(max(anchor.midX - size.width / 2, visible.minX + 4), max(visible.minX + 4, visible.maxX - size.width - 4))
        let top = min(anchor.minY, visible.maxY) - 4
        window.setFrameOrigin(NSPoint(x: x, y: max(visible.minY, top - size.height)))
        if model.testing { print("QA_STATUS_GEOMETRY anchor=\(anchor) frame=\(window.frame) topGap=\(anchor.minY-window.frame.maxY)"); fflush(stdout) }
    }
    func popoverWillShow(_ notification: Notification) {
        stopStatusMonitoring()
        let clicks: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        statusOutsideMonitor = NSEvent.addGlobalMonitorForEvents(matching: clicks) { [weak self] _ in
            guard let self, !self.statusContainsMouse() else { return }
            self.statusPopover?.performClose(nil)
        }
        statusLocalMonitor = NSEvent.addLocalMonitorForEvents(matching: [clicks, .keyDown]) { [weak self] event in
            guard let self, self.statusPopover?.isShown == true else { return event }
            if event.type == .keyDown {
                if event.keyCode == 53 { self.statusPopover?.performClose(nil); return nil }
            } else if event.window !== self.statusPopover?.contentViewController?.view.window,
                      event.window !== self.statusItem?.button?.window, !self.statusContainsMouse() {
                self.statusPopover?.performClose(nil)
            }
            return event
        }
    }
    func statusContainsMouse() -> Bool {
        let point = NSEvent.mouseLocation
        return statusPopover?.contentViewController?.view.window?.frame.contains(point) == true
            || statusItem?.button?.window?.frame.contains(point) == true
    }
    func popoverDidClose(_ notification: Notification) { stopStatusMonitoring() }
    func stopStatusMonitoring() {
        if let statusOutsideMonitor { NSEvent.removeMonitor(statusOutsideMonitor); self.statusOutsideMonitor = nil }
        if let statusLocalMonitor { NSEvent.removeMonitor(statusLocalMonitor); self.statusLocalMonitor = nil }
    }
    func installMainMenu() {
        let main = NSMenu(); let application = NSMenuItem(); let appMenu = NSMenu(title: "SparkleCopy")
        application.submenu = appMenu; main.addItem(application)
        let open = NSMenuItem(title: L("打开 SparkleCopy"), action: #selector(openMain), keyEquivalent: "0"); open.target = self; appMenu.addItem(open)
        let panel = NSMenuItem(title: L("显示剪贴板"), action: #selector(openPanel), keyEquivalent: "v"); panel.target = self; appMenu.addItem(panel); panelMenuItem = panel
        if model.testing {
            let testMenu = NSMenuItem(title: "QA: Menu bar", action: #selector(testStatusMenu), keyEquivalent: ""); testMenu.target = self; appMenu.addItem(testMenu)
            let capture = NSMenuItem(title: "QA: Capture history", action: #selector(testHistoryCapture), keyEquivalent: ""); capture.target = self; appMenu.addItem(capture)
        }
        appMenu.addItem(.separator())
        let quit = NSMenuItem(title: L("退出 SparkleCopy"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        quit.target = NSApp; appMenu.addItem(quit)
        let editing = NSMenuItem(); let editMenu = NSMenu(title: L("编辑")); editing.submenu = editMenu; main.addItem(editing)
        for (label, selector, key) in [("撤销", "undo:", "z"), ("重做", "redo:", "Z"), ("剪切", "cut:", "x"), ("拷贝", "copy:", "c"), ("粘贴", "paste:", "v"), ("全选", "selectAll:", "a")] {
            editMenu.addItem(NSMenuItem(title: L(label), action: Selector(selector), keyEquivalent: key))
        }
        let windows = NSMenuItem(); let windowMenu = NSMenu(title: L("窗口")); windows.submenu = windowMenu; main.addItem(windows)
        windowMenu.addItem(NSMenuItem(title: L("关闭窗口"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w"))
        windowMenu.addItem(NSMenuItem(title: L("最小化"), action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m"))
        NSApp.mainMenu = main; NSApp.windowsMenu = windowMenu
    }
    @objc func testStatusMenu() {
        DispatchQueue.main.async { [weak self] in self?.statusItem?.button?.performClick(nil) }
    }
    @objc func testHistoryCapture() {
        guard model.testing, !model.preview else { return }
        let board = NSPasteboard(name: .init("com.sparklecopy.refresh-ui.\(UUID())"))
        defer { board.releaseGlobally() }
        let marker = "SparkleCopyQA-Refresh-\(UUID())"
        board.setString(marker, forType: .string)
        model.poll(userInitiated: true, pasteboard: board)
        print("QA_HISTORY_CAPTURE \(marker)"); fflush(stdout)
    }
    @objc func openMain() { showMain() }
    @objc func openPanel() { togglePanel() }
    func showMain() {
        model.poll()
        statusPopover?.performClose(nil); hideQuick(restoreFocus: false)
        if mainWindow == nil {
            let window = ClipboardWindow(contentRect: NSRect(x: 0, y: 0, width: 864, height: 576), styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
            window.title = "SparkleCopy"
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.toolbar = NSToolbar(identifier: "SparkleCopyWindowChrome")
            window.toolbarStyle = .unifiedCompact
            window.toolbar?.allowsUserCustomization = false
            window.minSize = NSSize(width: 800, height: 520); window.isReleasedWhenClosed = false
            let host = NSHostingView(rootView: RootView(model: model))
            host.safeAreaRegions = []
            window.contentView = host
            // New layout has its own frame key, so previous oversized test frames
            // do not override the intentionally compact dimensions.
            window.setFrameAutosaveName(model.testing || model.preview ? "SparkleCopy.PreviewLibrary.v3" : "SparkleCopy.Library.v3")
            window.center(); window.delegate = self; mainWindow = window
        }
        if model.preview || model.testing { mainWindow?.title = "SparkleCopy · " + L("预览示例") }
        if let mainWindow, mainWindow.isMiniaturized { mainWindow.deminiaturize(nil) }
        mainWindow?.makeKeyAndOrderFront(nil); NSApp.activate()
        NotificationCenter.default.post(name: .copyMainShown, object: nil)
    }
    func togglePanel() {
        if quickPanel?.isVisible == true { hideQuick(restoreFocus: true) } else { showQuick() }
    }
    func hideQuick(restoreFocus: Bool) {
        guard quickPanel?.isVisible == true else { return }
        rememberVisiblePanel(); savePanelPositions()
        quickPanel?.orderOut(nil)
        if restoreFocus, NSWorkspace.shared.frontmostApplication?.processIdentifier == ProcessInfo.processInfo.processIdentifier {
            previousApplication?.activate()
        }
        previousApplication = nil
    }
    func showQuick(page: Page? = nil) {
        model.poll()
        statusPopover?.performClose(nil)
        let frontmost = NSWorkspace.shared.frontmostApplication
        if quickPanel?.isVisible != true {
            previousApplication = frontmost?.processIdentifier == ProcessInfo.processInfo.processIdentifier ? nil : frontmost
        }
        if let page { model.quickPage = page }
        if quickPanel == nil {
            let panel = ClipboardPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            panel.title = ""; panel.isFloatingPanel = true; panel.hidesOnDeactivate = false; panel.isMovable = true
            panel.level = .floating; panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            panel.isOpaque = false; panel.backgroundColor = .clear; panel.hasShadow = true
            panel.isReleasedWhenClosed = false; panel.becomesKeyOnlyIfNeeded = false
            panel.delegate = self
            panel.contentView = NSHostingView(rootView: QuickView(model: model, close: { [weak self] in self?.hideQuick(restoreFocus: true) }))
            quickPanel = panel
        }
        positionPanel(); quickPanel?.makeKeyAndOrderFront(nil)
        if model.testing, let panel = quickPanel { print("QA_PANEL width=\(panel.frame.width) height=\(panel.frame.height) level=\(panel.level.rawValue) hidesOnDeactivate=\(panel.hidesOnDeactivate) origin=\(panel.frame.origin)"); fflush(stdout) }
        NotificationCenter.default.post(name: .copyPanelShown, object: nil)
    }
    func positionKey(_ horizontal: Bool) -> String {
        let name = model.testing || model.preview ? "PreviewQuickPanel" : "QuickPanel"
        return "SparkleCopy.\(name).LastOrigin.\(horizontal ? "horizontal" : "vertical").v1"
    }
    func savedPanelOrigin(_ horizontal: Bool) -> NSPoint? {
        if let origin = panelOrigins[horizontal] { return origin }
        guard let values = UserDefaults.standard.array(forKey: positionKey(horizontal)) as? [Double],
              values.count == 2, values.allSatisfy(\.isFinite) else { return nil }
        return NSPoint(x: values[0], y: values[1])
    }
    func savePanelPositions() {
        positionSaveWork?.cancel(); positionSaveWork = nil
        for (layout, origin) in panelOrigins where origin.x.isFinite && origin.y.isFinite {
            let values = [Double(origin.x), Double(origin.y)], key = positionKey(layout)
            guard UserDefaults.standard.array(forKey: key) as? [Double] != values else { continue }
            UserDefaults.standard.set(values, forKey: key)
            if model.testing { print("QA_PANEL_POSITION_SAVED horizontal=\(layout) origin=\(origin)"); fflush(stdout) }
        }
    }
    func rememberVisiblePanel() {
        guard let panel = quickPanel, panel.isVisible, let layout = activePanelLayout else { return }
        panelOrigins[layout] = panel.frame.origin
    }
    func positionPanel() {
        guard let panel = quickPanel else { return }
        let horizontal = model.state.preferences.horizontal
        let size = horizontal ? NSSize(width: 820, height: 294) : NSSize(width: 620, height: 430)
        let saved = savedPanelOrigin(horizontal)
        guard let frame = PanelPlacement.frame(savedOrigin: saved, size: size, visibleFrames: NSScreen.screens.map(\.visibleFrame), pointer: NSEvent.mouseLocation, horizontal: horizontal) else { return }
        positioningPanel = true; activePanelLayout = horizontal
        panel.setFrame(frame, display: true)
        positioningPanel = false
        if model.testing {
            print("QA_PANEL_RESTORE horizontal=\(horizontal) saved=\(String(describing: saved)) frame=\(frame) screens=\(NSScreen.screens.map { "\($0.frame)@\($0.backingScaleFactor)" })")
            fflush(stdout)
        }
    }
    func windowDidMove(_ notification: Notification) {
        guard !positioningPanel, let panel = quickPanel, notification.object as? NSWindow === panel,
              let layout = activePanelLayout else { return }
        panelOrigins[layout] = panel.frame.origin
        positionSaveWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.savePanelPositions() }
        positionSaveWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: work)
    }
    func registerShortcut() {
        if let hotkey { UnregisterEventHotKey(hotkey); self.hotkey = nil }
        if let localModifierMonitor { NSEvent.removeMonitor(localModifierMonitor); self.localModifierMonitor = nil }
        if let globalModifierMonitor { NSEvent.removeMonitor(globalModifierMonitor); self.globalModifierMonitor = nil }
        doubleTap.reset()
        let selection = model.state.preferences.shortcut
        panelMenuItem?.keyEquivalent = ["none", "doubleCommand", "doubleOption"].contains(selection) ? "" : "v"
        switch selection {
        case "optionCommandV": panelMenuItem?.keyEquivalentModifierMask = [.option, .command]
        case "controlOptionV": panelMenuItem?.keyEquivalentModifierMask = [.control, .option]
        default: panelMenuItem?.keyEquivalentModifierMask = [.shift, .command]
        }
        model.shortcutFailed = false
        guard selection != "none", !model.preview else { return }
        if selection == "doubleCommand" || selection == "doubleOption" {
            let mask: NSEvent.EventTypeMask = [.flagsChanged, .keyDown, .keyUp, .leftMouseDown, .rightMouseDown, .otherMouseDown, .scrollWheel, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged]
            localModifierMonitor = NSEvent.addLocalMonitorForEvents(matching: mask) { [weak self] event in
                self?.handleModifier(event); return event
            }
            if model.modifierAccess && CGPreflightListenEventAccess() {
                globalModifierMonitor = NSEvent.addGlobalMonitorForEvents(matching: mask) { [weak self] event in self?.handleModifier(event) }
                model.shortcutFailed = globalModifierMonitor == nil
            }
            if model.testing { print("QA_MODIFIER selection=\(selection) global=\(globalModifierMonitor != nil) permission=\(CGPreflightListenEventAccess())"); fflush(stdout) }
            return
        }
        if handler == nil {
            var event = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            let result = InstallEventHandler(GetApplicationEventTarget(), { _, _, refcon in
                guard let refcon else { return OSStatus(eventNotHandledErr) }
                let delegate = Unmanaged<AppDelegate>.fromOpaque(refcon).takeUnretainedValue()
                Task { @MainActor in delegate.togglePanel() }; return noErr
            }, 1, &event, Unmanaged.passUnretained(self).toOpaque(), &handler)
            guard result == noErr else { model.shortcutFailed = true; return }
        }
        let modifiers: UInt32
        switch selection { case "optionCommandV": modifiers = UInt32(optionKey | cmdKey); case "controlOptionV": modifiers = UInt32(controlKey | optionKey); default: modifiers = UInt32(shiftKey | cmdKey) }
        model.shortcutFailed = RegisterEventHotKey(UInt32(kVK_ANSI_V), modifiers, EventHotKeyID(signature: hotkeySignature, id: 1), GetApplicationEventTarget(), 0, &hotkey) != noErr
    }
    func handleModifier(_ event: NSEvent) {
        guard event.type == .flagsChanged else { doubleTap.reset(); return }
        let target: NSEvent.ModifierFlags = model.state.preferences.shortcut == "doubleOption" ? .option : .command
        let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift, .function])
        if doubleTap.update(pressed: modifiers.contains(target), otherModifiers: !modifiers.subtracting(target).isEmpty, time: event.timestamp) {
            if model.testing { print("QA_DOUBLE_TRIGGER \(model.state.preferences.shortcut)"); fflush(stdout) }
            togglePanel()
        }
    }
    @objc func systemLanguageChanged(_ notification: Notification) { model.refreshSystemLanguage() }
    func applicationDidBecomeActive(_ notification: Notification) {
        model.refreshSystemLanguage(); model.refreshModifierAccess(); model.refreshClipboardAccess()
        model.refreshLoginStatus()
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool { showMain(); return true }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard !model.dataTransferBusy, mainWindow?.attachedSheet == nil,
              quickPanel?.attachedSheet == nil else {
            (quickPanel?.attachedSheet ?? mainWindow?.attachedSheet)?.makeKeyAndOrderFront(nil)
            return .terminateCancel
        }
        if model.waitingToQuit { return .terminateLater }
        guard model.waitForWrites({ [weak self] saved in
            self?.quitTimer?.invalidate()
            self?.quitTimer = nil
            if let sheet = self?.quitAlert?.window { sheet.sheetParent?.endSheet(sheet) }
            self?.quitAlert = nil
            sender.reply(toApplicationShouldTerminate: saved)
        }) else { return .terminateNow }
        let timer = Timer(timeInterval: 1.5, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.showQuitProgress() }
        }
        quitTimer = timer
        RunLoop.main.add(timer, forMode: .common)
        RunLoop.main.add(timer, forMode: .modalPanel)
        return .terminateLater
    }
    private func showQuitProgress() {
        guard model.waitingToQuit else { return }
        guard let host = mainWindow, host.attachedSheet == nil else { model.cancelQuit(); return }
        let alert = NSAlert()
        quitAlert = alert
        alert.messageText = L("正在保存，完成后将退出。")
        alert.addButton(withTitle: L("取消退出"))
        host.makeKeyAndOrderFront(nil)
        alert.beginSheetModal(for: host) { [weak self] response in
            if response == .alertFirstButtonReturn { self?.model.cancelQuit() }
        }
    }
    func applicationWillTerminate(_ notification: Notification) {
        rememberVisiblePanel(); savePanelPositions()
        stopStatusMonitoring()
        model.restoreTestClipboard()
        if let hotkey { UnregisterEventHotKey(hotkey) }; if let handler { RemoveEventHandler(handler) }
        if let localModifierMonitor { NSEvent.removeMonitor(localModifierMonitor) }; if let globalModifierMonitor { NSEvent.removeMonitor(globalModifierMonitor) }
    }
}
struct StatusMenuView: View {
    @ObservedObject var model: AppModel
    var open: (Page) -> Void
    var openMain: () -> Void
    var quit: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme

    private func count(for page: Page) -> Int {
        switch page {
        case .history: model.state.clips.reduce(0) { $0 + ($1.isPhrase ? 0 : 1) }
        case .phrases: model.state.clips.reduce(0) { $0 + ($1.isPhrase ? 1 : 0) }
        case .favorites: model.state.clips.reduce(0) { $0 + ($1.favorite ? 1 : 0) }
        default: 0
        }
    }

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 8) {
                Image(nsImage: SparkleTheme.icon)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 24, height: 24)
                    .shadow(color: .black.opacity(0.14), radius: 2, y: 1)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text("SparkleCopy")
                        .font(.system(size: 12.5, weight: .semibold))
                        .tracking(-0.2)
                        .foregroundStyle(PaperPalette.ink)
                    Text(L("拷贝之间，自有从容"))
                        .font(.system(size: 9.5))
                        .foregroundStyle(PaperPalette.subdued)
                        .lineLimit(1)
                        .minimumScaleFactor(0.76)
                }
                Spacer(minLength: 3)
                Button(action: openMain) {
                    Image(systemName: "macwindow")
                        .font(.system(size: 12, weight: .medium))
                }
                .buttonStyle(ToolbarIconStyle(size: 26))
                .help(L("打开 SparkleCopy"))
                .accessibilityLabel(L("打开 SparkleCopy"))
            }
            .padding(.horizontal, 6)
            .frame(height: 36)

            HairlineDivider(subtle: true)

            VStack(spacing: 2) {
                ForEach([Page.history, .phrases, .favorites], id: \.self) { page in
                    StatusMenuRow(page: page, count: model.ready ? count(for: page) : nil) { open(page) }
                }
            }

            HairlineDivider(subtle: true)

            HStack(spacing: 6) {
                StatusRecordingButton(
                    active: model.recordingStatus == "正在记录",
                    title: L(model.isRecording ? "暂停记录" : "开始记录")
                ) {
                    model.setRecording(!model.isRecording)
                }

                Spacer(minLength: 3)

                Button(action: quit) {
                    Image(systemName: "power")
                        .font(.system(size: 11.5, weight: .medium))
                }
                .buttonStyle(ToolbarIconStyle(size: 26, destructive: true))
                .help(L("退出 SparkleCopy"))
                .accessibilityLabel(L("退出 SparkleCopy"))
            }
            .padding(.horizontal, 4)
            .frame(height: 30)
        }
        .font(.system(size: 12))
        .foregroundStyle(PaperPalette.ink)
        .padding(8)
        .frame(width: 232, height: 202)
        .background(PopoverSurface(radius: 12))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [
                            scheme == .dark ? Color.white.opacity(0.14) : Color.black.opacity(0.08),
                            scheme == .dark ? Color.white.opacity(0.06) : Color.black.opacity(0.10)
                        ],
                        startPoint: .top, endPoint: .bottom
                    ),
                    lineWidth: 0.75
                )
                .allowsHitTesting(false)
        }
        .tint(PaperPalette.accent)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: model.isRecording)
    }
}

private struct StatusRecordingButton: View {
    let active: Bool
    let title: String
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Circle()
                    .fill(active ? PaperPalette.positive : PaperPalette.warning)
                    .frame(width: 6, height: 6)
                Text(title)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(PaperPalette.ink)
                    .lineLimit(1)
            }
            .padding(.horizontal, 9)
            .frame(height: 24)
            .background(
                hover ? PaperPalette.hoverFill : PaperPalette.capsule,
                in: Capsule(style: .circular)
            )
            .overlay {
                Capsule(style: .circular)
                    .strokeBorder(PaperPalette.subtleLine, lineWidth: 0.5)
            }
            .contentShape(Capsule(style: .circular))
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .onHover { hover = $0 }
    }
}

private struct StatusMenuRow: View {
    let page: Page
    let count: Int?
    let action: () -> Void
    @State private var hover = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var iconStyle: (ink: Color, fill: Color) {
        switch page {
        case .history: (PaperPalette.accent, PaperPalette.selection)
        case .phrases: (PaperPalette.kind("link").ink, PaperPalette.kind("link").fill)
        case .favorites: (PaperPalette.star, PaperPalette.warningFill)
        default: (PaperPalette.accent, PaperPalette.selection)
        }
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: page.symbol)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(iconStyle.ink)
                    .frame(width: 22, height: 22)
                    .background(iconStyle.fill, in: RoundedRectangle(cornerRadius: 5.5, style: .continuous))
                    .accessibilityHidden(true)
                Text(L(page.rawValue))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(PaperPalette.ink)
                    .lineLimit(1)
                Spacer(minLength: 4)
                if let count {
                    Text(verbatim: "\(count)")
                        .font(.system(size: 10.5))
                        .monospacedDigit()
                        .foregroundStyle(PaperPalette.tertiary)
                }
                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(hover ? PaperPalette.subdued : PaperPalette.tertiary)
            }
            .padding(.horizontal, 6)
            .frame(height: 31)
            .background(
                RoundedRectangle(cornerRadius: 7.5, style: .continuous)
                    .fill(hover ? PaperPalette.hoverFill : .clear)
            )
            .contentShape(RoundedRectangle(cornerRadius: 7.5, style: .continuous))
        }
        .buttonStyle(.plain)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.11), value: hover)
        .onHover { hover = $0 }
    }
}

struct QuickView: View {
    @ObservedObject var model: AppModel
    var close: () -> Void
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @Namespace private var tabNamespace

    @FocusState private var focusedModule: Page?
    private let modules: [Page] = [.history, .phrases, .favorites]

    private var moduleSelector: some View {
        HStack(spacing: 2) {
            ForEach(modules, id: \.self) { page in
                let isSelected = model.quickPage == page
                Button {
                    if reduceMotion {
                        model.quickPage = page
                    } else {
                        withAnimation(.spring(response: 0.24, dampingFraction: 0.86)) {
                            model.quickPage = page
                        }
                    }
                } label: {
                    ViewThatFits(in: .horizontal) {
                        Label(L(page.rawValue), systemImage: page.symbol).fixedSize()
                        Text(L(page.rawValue)).lineLimit(1).minimumScaleFactor(0.72)
                    }
                    .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
                    .foregroundStyle(isSelected ? PaperPalette.ink : PaperPalette.subdued)
                    .frame(maxWidth: .infinity)
                    .frame(height: 25)
                    .background {
                        if isSelected {
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(PaperPalette.elevatedControl)
                                .shadow(color: .black.opacity(scheme == .dark ? 0.28 : 0.07), radius: 2, y: 0.75)
                                .overlay {
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .strokeBorder(PaperPalette.line, lineWidth: 0.6)
                                }
                                .matchedGeometryEffect(id: "quickTab", in: tabNamespace)
                        }
                    }
                    .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                }
                .buttonStyle(.plain)
                .focused($focusedModule, equals: page)
                .accessibilityLabel(L(page.rawValue))
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(2.5)
        .frame(width: 270)
        .background(PaperPalette.capsule, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(PaperPalette.subtleLine, lineWidth: 0.6)
        }
        .onKeyPress(keys: [.leftArrow, .rightArrow]) { press in
            guard let focusedModule, let index = modules.firstIndex(of: focusedModule) else { return .ignored }
            let offset = press.key == .leftArrow ? -1 : 1
            let target = modules[min(max(index + offset, 0), modules.count - 1)]
            model.quickPage = target
            self.focusedModule = target
            return .handled
        }
        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
    }

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                moduleSelector
                HStack {
                    Spacer()
                    Button(action: close) {
                        Image(systemName: "xmark")
                            .font(.system(size: 10, weight: .semibold))
                            .frame(width: 22, height: 22)
                            .background(PaperPalette.capsule, in: Circle())
                    }
                    .buttonStyle(ToolbarIconStyle(size: 24))
                    .help(L("收起"))
                    .accessibilityLabel(L("收起"))
                }
            }
            .frame(height: 38)
            .padding(.horizontal, 12)
            .overlay(alignment: .bottom) { HairlineDivider() }

            LibraryView(model: model, page: model.quickPage, compact: true, dismiss: close)
        }
        .background(PopoverSurface(radius: 14, material: .hudWindow))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [
                            scheme == .dark ? Color.white.opacity(0.16) : Color.black.opacity(0.10),
                            scheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.13)
                        ],
                        startPoint: .top, endPoint: .bottom
                    ),
                    lineWidth: 0.75
                )
                .allowsHitTesting(false)
        }
        .overlay {
            RoundedRectangle(cornerRadius: 13.25, style: .continuous)
                .strokeBorder(PaperPalette.rim, lineWidth: 0.5)
                .padding(0.75)
                .allowsHitTesting(false)
        }
        .tint(PaperPalette.accent)
        .environment(\.locale, Locale(identifier: model.displayLanguage))
        .onExitCommand(perform: close)
        .alert("SparkleCopy", isPresented: Binding(get: { model.message != nil }, set: { if !$0 { model.message = nil } })) {
            Button(L("好"), role: .cancel) { model.message = nil }
        } message: { Text(model.message ?? "") }
    }
}
MainActor.assumeIsolated {
    if let i = ProcessInfo.processInfo.arguments.firstIndex(of: "--drag-snapshot-checks"), i + 1 < ProcessInfo.processInfo.arguments.count {
        do { try UIAuditChecks.dragPreviews(output: URL(fileURLWithPath: ProcessInfo.processInfo.arguments[i + 1], isDirectory: true)); exit(0) } catch { fputs("DRAG PREVIEW FAILED: \(error)\n", stderr); exit(1) }
    }
    if let i = ProcessInfo.processInfo.arguments.firstIndex(of: "--ui-snapshot-checks"), i + 1 < ProcessInfo.processInfo.arguments.count {
        do { try UIAuditChecks.run(output: URL(fileURLWithPath: ProcessInfo.processInfo.arguments[i + 1], isDirectory: true)); exit(0) } catch { fputs("LAYOUT AUDIT FAILED: \(error)\n", stderr); exit(1) }
    }
    if ProcessInfo.processInfo.arguments.contains("--audit-checks") {
        do { try AuditChecks.run(); exit(0) } catch { fputs("MODEL AUDIT FAILED: \(error)\n", stderr); exit(1) }
    }
    if ProcessInfo.processInfo.arguments.contains("--self-test") {
        do { try SelfChecks.run(); exit(0) } catch { fputs("SELF CHECK FAILED: \(error)\n", stderr); exit(1) }
    }
    if ProcessInfo.processInfo.arguments.contains("--inspect-test-clipboard") {
        let pb = NSPasteboard.general
        let text = pb.string(forType: .string) ?? ""
        var report: [String: Any] = ["types": pb.types?.map(\.rawValue) ?? []]
        if text.contains("SparkleCopyQA-19") { report["text"] = text }
        if let urls = pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
           urls.allSatisfy({ $0.path.contains("revision-19-items-20261019") }) { report["qa_files"] = urls.map(\.lastPathComponent) }
        print(String(data: try! JSONSerialization.data(withJSONObject: report, options: [.sortedKeys]), encoding: .utf8)!); exit(0)
    }
    if ProcessInfo.processInfo.arguments.contains("--audit-state") {
        do {
            let url = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("SparkleCopy/library.json")
            let data = try Data(contentsOf: url), state = try JSONDecoder().decode(LibrarySnapshot.self, from: data)
            let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
            func hash(_ data: Data) -> String { SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() }
            let report: [String: Any] = ["raw_sha256": hash(data), "clips_sha256": hash(try encoder.encode(state.clips)), "count": state.clips.count, "version": state.version, "preferences": try JSONSerialization.jsonObject(with: encoder.encode(state.preferences))]
            print(String(data: try JSONSerialization.data(withJSONObject: report, options: [.sortedKeys]), encoding: .utf8)!); exit(0)
        } catch { fputs("AUDIT FAILED: \(error)\n", stderr); exit(1) }
    }
    let app = NSApplication.shared; let delegate = AppDelegate(); app.delegate = delegate
    withExtendedLifetime(delegate) { app.run() }
}
