import SwiftUI
import AppKit
#if SWIFT_PACKAGE
import CopyCore
#endif

enum Page: String, CaseIterable, Sendable {
    case history = "剪贴板", phrases = "快捷用语", favorites = "收藏", settings = "软件设置", language = "语言", updates = "版本管理", about = "关于"
    var symbol: String {
        switch self {
        case .history: "clipboard"
        case .phrases: "text.bubble"
        case .favorites: "star"
        case .settings: "slider.horizontal.3"
        case .language: "globe"
        case .updates: "arrow.clockwise.circle"
        case .about: "sparkles"
        }
    }
}

struct RootView: View {
    @ObservedObject var model: AppModel
    @Namespace private var navNamespace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            toolbar.zIndex(2)
            HairlineDivider()
            Group {
                switch model.mainPage {
                case .settings: SettingsView(model: model).id(model.displayLanguage)
                case .language: LanguageView(model: model)
                case .updates: UpdatesView(updates: model.updates)
                case .about: AboutView()
                default: LibraryView(model: model, page: model.mainPage)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            HairlineDivider()
            Footer(model: model)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(PaperPalette.surface)
        .tint(PaperPalette.accent)
        .environment(\.locale, Locale(identifier: model.displayLanguage))
        .onExitCommand { NSApp.keyWindow?.orderOut(nil) }
        .alert("SparkleCopy", isPresented: Binding(get: { model.message != nil }, set: { if !$0 { model.message = nil } })) {
            Button(L("好"), role: .cancel) { model.message = nil }
        } message: { Text(model.message ?? "") }
        .alert(L("启用跨应用双击呼出"), isPresented: $model.showModifierPermissionPrompt) {
            Button(L("允许输入监控"), action: model.requestModifierAccess)
            Button(L("稍后"), role: .cancel) {}
        } message: {
            Text(L("双击 Command 或 Option 在其他应用中呼出，需要这台 Mac 允许输入监控。仅用于识别呼出操作，不记录键入文字。未允许时，双击仅在 SparkleCopy 内可用。"))
        }
    }

    private var toolbar: some View {
        ZStack {
            HStack(spacing: 8) {
                Color.clear.frame(width: 68, height: 1).accessibilityHidden(true)
                Image(nsImage: SparkleTheme.icon)
                    .resizable()
                    .frame(width: 24, height: 24)
                    .shadow(color: .black.opacity(0.12), radius: 2, y: 1)
                    .accessibilityHidden(true)
                Text("SparkleCopy")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(PaperPalette.ink)
                Spacer()
                HStack(spacing: 4) {
                    tool(.settings, showsTitle: model.displayLanguage.hasPrefix("zh"))
                    tool(.language)
                    tool(.updates)
                    tool(.about)
                }
            }
            .padding(.horizontal, 14)

            HStack(spacing: 2) {
                ForEach([Page.history, .phrases, .favorites], id: \.self) { page in
                    let isSelected = model.mainPage == page
                    Button {
                        if reduceMotion {
                            model.mainPage = page
                        } else {
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                                model.mainPage = page
                            }
                        }
                    } label: {
                        Label(L(page.rawValue), systemImage: page.symbol)
                            .lineLimit(1)
                            .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                            .foregroundStyle(isSelected ? PaperPalette.ink : PaperPalette.subdued)
                            .padding(.horizontal, 12)
                            .frame(height: 28)
                            .background {
                                if isSelected {
                                    Capsule()
                                        .fill(PaperPalette.raised)
                                        .shadow(color: .black.opacity(0.08), radius: 3, y: 1)
                                        .overlay {
                                            Capsule().strokeBorder(PaperPalette.line, lineWidth: 0.6)
                                        }
                                        .matchedGeometryEffect(id: "mainTab", in: navNamespace)
                                }
                            }
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
            .padding(3)
            .background(PaperPalette.capsule, in: Capsule())
            .overlay { Capsule().strokeBorder(PaperPalette.line, lineWidth: 0.5) }
        }
        .frame(height: 52)
        .foregroundStyle(PaperPalette.ink)
        .background(PaperPalette.chrome)
    }

    private func tool(_ page: Page, showsTitle: Bool = false) -> some View {
        let isSelected = model.mainPage == page
        return Button {
            if reduceMotion {
                model.mainPage = page
            } else {
                withAnimation(.easeOut(duration: 0.16)) { model.mainPage = page }
            }
        } label: {
            if showsTitle {
                Label(L(page.rawValue), systemImage: page.symbol)
                    .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
            } else {
                Image(systemName: page == .about ? "info.circle" : page.symbol)
            }
        }
        .buttonStyle(ToolbarIconStyle(active: isSelected, size: 28))
        .accessibilityLabel(L(page.rawValue))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .help(L(page.rawValue))
    }
}

struct Footer: View {
    @ObservedObject var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ViewThatFits(in: .horizontal) {
            bar(showPrivacy: true, shortLegal: false)
            bar(showPrivacy: false, shortLegal: false)
            bar(showPrivacy: false, shortLegal: true)
        }
        .padding(.horizontal, 14)
        .frame(height: 36)
        .foregroundStyle(PaperPalette.subdued)
        .background(PaperPalette.chrome)
        .animation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.85), value: model.notice.isEmpty)
    }

    private func bar(showPrivacy: Bool, shortLegal: Bool) -> some View {
        let recordingActive = model.recordingStatus == "正在记录"
        return HStack(spacing: 10) {
            HStack(spacing: 6) {
                Circle()
                    .fill(recordingActive ? PaperPalette.positive : PaperPalette.warning)
                    .frame(width: 6.5, height: 6.5)
                    .shadow(color: (recordingActive ? PaperPalette.positive : PaperPalette.warning).opacity(0.5), radius: 3)
                Text(L(model.recordingStatus))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(PaperPalette.ink.opacity(0.85))
                    .fixedSize()
            }

            if model.mainPage == .history {
                Button { model.setRecording(!model.isRecording) } label: {
                    Label(L(model.isRecording ? "暂停记录" : "开始记录"),
                          systemImage: model.isRecording ? "pause.fill" : "play.fill")
                        .font(.system(size: 10.5, weight: .medium))
                }
                .buttonStyle(PaperButton(height: 22, padding: 8, radius: 6))
                .disabled(!model.ready)
            }

            if showPrivacy {
                HairlineDivider(vertical: true).frame(height: 12)
                Label(L("内容仅保存在这台 Mac"), systemImage: "lock.shield")
                    .font(.system(size: 10.5))
                    .foregroundStyle(PaperPalette.subdued)
                    .fixedSize()
            } else {
                Image(systemName: "lock.shield")
                    .font(.system(size: 10.5))
                    .help(L("内容仅保存在这台 Mac"))
                    .accessibilityLabel(L("内容仅保存在这台 Mac"))
            }

            Spacer(minLength: 6)

            if !model.notice.isEmpty {
                HStack(spacing: 4) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 10.5))
                    Text(model.notice)
                        .font(.system(size: 10.5, weight: .semibold))
                        .lineLimit(1)
                }
                .foregroundStyle(PaperPalette.positive)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(PaperPalette.positiveFill, in: Capsule())
                .transition(.opacity.combined(with: .scale(scale: 0.94)))
            }

            Button { model.legal.show(model) } label: {
                if shortLegal { Image(systemName: "checkmark.shield") }
                else { Label(L("隐私政策&服务条款&许可证"), systemImage: "checkmark.shield").fixedSize() }
            }
            .font(.system(size: 10.5))
            .buttonStyle(DocumentLinkStyle())
            .accessibilityLabel(L("隐私政策&服务条款&许可证"))
            .help(L("隐私政策&服务条款&许可证"))

            Text(verbatim: Distribution.version)
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(PaperPalette.tertiary)
                .fixedSize()
        }
    }
}

struct ShortcutHint: View {
    @ObservedObject var model: AppModel
    private var needsAttention: Bool {
        (model.shortcutFailed && model.state.preferences.shortcut != "none")
            || (model.usesDoubleModifierShortcut && !model.modifierAccess)
    }

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "command")
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(needsAttention ? PaperPalette.warning : PaperPalette.accent)
            Text(model.shortcutHint)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(needsAttention ? PaperPalette.warning : PaperPalette.subdued)
                .lineLimit(2)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 3.5)
        .background(needsAttention ? PaperPalette.warningFill : PaperPalette.capsule, in: Capsule())
        .hairlineBorder(12, color: needsAttention ? PaperPalette.warning.opacity(0.25) : PaperPalette.line)
    }
}

private struct HistoryHead: Equatable {
    let id: UUID
    let lastUsed: Date
    init(_ clip: Clip) { id = clip.id; lastUsed = clip.lastUsed }
}

private struct ClipThumbnail<Content: View>: View {
    let model: AppModel
    let clip: Clip
    @ViewBuilder let content: (ClipImagePreview?) -> Content
    @State private var loaded: (String, ClipImagePreview?)?

    var body: some View {
        let current = loaded?.0 == clip.fingerprint ? loaded?.1 : model.cachedPreview(for: clip)
        content(model.preview ? model.imagePreview(for: clip) : current)
            .task(id: clip.fingerprint) {
                guard !model.preview else { return }
                let result = await model.loadThumbnail(for: clip)
                guard !Task.isCancelled else { return }
                loaded = (clip.fingerprint, result)
            }
    }
}

struct LibraryFilter: Equatable, Sendable {
    let revision: UInt64
    let page: Page
    let kind: ClipKind?
    let group: String?
    let query: String

    func results(in snapshot: LibrarySnapshot) -> [Clip] {
        let matcher = ClipQuery(query)
        let scope: GroupScope? = page == .phrases ? .phrases : page == .favorites ? .favorites : nil
        let source = scope.map { snapshot.orderedClips($0) } ?? snapshot.clips.sorted { $0.lastUsed > $1.lastUsed }
        var result: [Clip] = []
        for clip in source {
            if Task.isCancelled { return [] }
            let included = page == .phrases ? clip.isPhrase : page == .favorites ? clip.favorite : !clip.isPhrase
            let assigned = page == .favorites ? clip.favoriteGroup : clip.group
            if included && (kind == nil || clip.kind == kind) && (group == nil || assigned == group) && matcher.matches(clip) {
                result.append(clip)
            }
        }
        return result
    }

    func backgroundResults(in snapshot: LibrarySnapshot) async -> [Clip] {
        let worker = Task.detached(priority: .userInitiated) { results(in: snapshot) }
        return await withTaskCancellationHandler { await worker.value } onCancel: { worker.cancel() }
    }
}

struct LibraryView: View {
    @ObservedObject var model: AppModel
    var page: Page = .history
    var compact = false
    var dismiss: (() -> Void)?
    @State private var query = ""
    @State private var kind: ClipKind?
    @State private var selected: UUID?
    @State private var group: String?
    @State private var editor = false
    @State private var editing: Clip?
    @State private var deleting: Clip?
    @State private var manageGroups = false
    @State var selecting = false
    @State var selection = Set<UUID>()
    @State private var batchBusy = false
    @State private var batchDeletion: Set<UUID>?
    @State private var selectionAnchor: UUID?
    @State private var orderListID = UUID()
    @State private var displayRequest = UUID()
    @State private var hoveredCard: UUID?
    @State private var hoveredRow: UUID?
    @FocusState private var searchFocused: Bool
    @Namespace private var filterNamespace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    private var scope: GroupScope? { page == .phrases ? .phrases : page == .favorites ? .favorites : nil }

    @FocusState private var cardsFocused: Bool
    @State private var response: (filter: LibraryFilter, clips: [Clip])?
    private var filter: LibraryFilter {
        LibraryFilter(revision: model.revision, page: page, kind: kind, group: group, query: query)
    }
    private var backgroundFilter: LibraryFilter? {
        !query.isEmpty && model.libraryBytes >= 1_048_576 ? filter : nil
    }
    private var searching: Bool { backgroundFilter.map { $0 != response?.filter } ?? false }
    private var clips: [Clip] {
        if let key = backgroundFilter { return response?.filter == key ? response?.clips ?? [] : [] }
        return filter.results(in: model.state)
    }

    private var chosen: Clip? {
        let visible = clips
        return visible.first { $0.id == selected } ?? visible.first
    }

    var body: some View {
        let clips = self.clips
        let chosen = clips.first { $0.id == selected } ?? clips.first
        let head = page == .history ? clips.first.map(HistoryHead.init) : nil
        let layout = Group {
            if compact {
                VStack(spacing: 0) {
                    header
                    HairlineDivider()
                    if !model.ready || clips.isEmpty { unavailable }
                    else if model.state.preferences.horizontal { horizontalList(clips, chosen: chosen?.id, head: head) }
                    else { splitLibrary(clips, chosen: chosen, head: head) }
                    counter(clips.count)
                }
            } else {
                splitLibrary(clips, chosen: chosen, head: head)
            }
        }

        let request = backgroundFilter
        let library = layout.tint(PaperPalette.accent)
        .task(id: request) {
            guard let request else { response = nil; return }
            let rows = await request.backgroundResults(in: model.state)
            guard !Task.isCancelled, request == backgroundFilter else { return }
            response = (request, rows)
            selection.formIntersection(Set(rows.map(\.id)))
        }
        .background(LibraryKeyboard(handle: { key in
            if key == 53, selecting { endSelection(); return true }
            if key == 53, let dismiss { dismiss(); return true }
            let index = clips.firstIndex { $0.id == chosen?.id } ?? 0
            let horizontal = compact && model.state.preferences.horizontal && cardsFocused && !searchFocused
            if key == 125 || key == 126 || (horizontal && (key == 123 || key == 124)) {
                let delta = (key == 125 || key == 124) ? 1 : -1
                if !clips.isEmpty { selected = clips[min(max(index + delta, 0), clips.count - 1)].id }
                return true
            }
            if key == 36 || key == 76 || (selecting && key == 49) { if let clip = chosen { if selecting { select(clip.id) } else { model.copy(clip) } }; return true }
            return false
        }, copy: {
            guard !selecting, let clip = chosen else { return false }
            model.copy(clip); return true
        }, copySelection: { if !selecting { model.copySelection($0) } }, selectAll: {
            guard selecting, !batchBusy else { return false }
            selection = Set(clips.map(\.id)); return true
        }))

        let filteredLibrary = library.onChange(of: page) { _, _ in query = ""; kind = nil; group = nil; selected = nil; endSelection() }
        .onChange(of: query) { _, _ in selected = nil; selection.removeAll(); selectionAnchor = nil }
        .onChange(of: kind) { _, _ in selected = nil; selection.removeAll(); selectionAnchor = nil }
        .onChange(of: group) { _, _ in selected = nil; selection.removeAll(); selectionAnchor = nil }
        .onChange(of: clips.map(\.id)) { _, ids in if !searching { selection.formIntersection(Set(ids)) } }
        .onReceive(model.groupRenamed) { change in
            if scope == change.scope && group == change.old { group = change.name }
        }
        .onDisappear { model.clipDragCoordinator.cancel() }
        .onChange(of: model.state.phraseGroups) { _, _ in resetMissingGroup() }
        .onChange(of: model.state.favoriteGroups) { _, _ in resetMissingGroup() }

        filteredLibrary.onAppear { if page == .history { prepareForDisplay() } }
        .onReceive(NotificationCenter.default.publisher(for: .copyPanelShown)) { _ in if compact { prepareForDisplay() } }
        .onReceive(NotificationCenter.default.publisher(for: .copyMainShown)) { _ in if !compact && page == .history { prepareForDisplay() } }
        .sheet(isPresented: $editor) { PhraseEditor(model: model, clip: editing, initialGroup: group ?? "") }
        .sheet(isPresented: $manageGroups) { if let scope { GroupManager(model: model, scope: scope) } }
        .alert(L("删除这条内容？"), isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } })) {
            Button(L("取消"), role: .cancel) { deleting = nil }
            Button(L("删除"), role: .destructive) { if let id = deleting?.id { model.remove(id) }; deleting = nil }
        } message: { Text(L("此操作仅移除 SparkleCopy 中的记录，不会删除原始文件。")) }
        .alert(L("删除选中的内容？"), isPresented: Binding(get: { batchDeletion != nil }, set: { if !$0 { batchDeletion = nil } })) {
            Button(L("取消"), role: .cancel) { batchDeletion = nil }
            Button(L("删除"), role: .destructive) {
                if let ids = batchDeletion, let scope {
                    batchBusy = true
                    model.remove(ids, scope: scope) { saved in
                        batchBusy = false
                        if saved { selection.subtract(ids) }
                    }
                }
                batchDeletion = nil
            }
        } message: {
            Text(Localization.itemCount(batchDeletion?.count ?? 0, language: model.displayLanguage) + "\n" + L("选中的记录会从快捷用语、收藏及剪贴板中移除，不会删除原始文件。此操作无法撤销。"))
        }
    }

    private func splitLibrary(_ clips: [Clip], chosen: Clip?, head: HistoryHead?) -> some View {
        HSplitView {
            VStack(spacing: 0) {
                if !compact { header }
                if model.ready && !clips.isEmpty {
                    recordList(clips, chosen: chosen?.id, head: head)
                } else {
                    Spacer(minLength: 0)
                }
                if !compact {
                    HairlineDivider()
                    counter(clips.count)
                }
            }
            .frame(minWidth: compact ? 186 : 254, idealWidth: compact ? 228 : 308,
                   maxWidth: compact ? 240 : 340, maxHeight: .infinity, alignment: .topLeading)
            .background {
                if !compact { SidebarSurface().ignoresSafeArea(.container, edges: .top) }
            }

            Group {
                if selecting { batchSummary(clips: clips) }
                else if model.ready, let clip = chosen {
                    detail(clip)
                        .id(clip.id.uuidString + clip.fingerprint + clip.title + (colorScheme == .dark ? "D" : "L"))
                } else { unavailable }
            }
            .frame(minWidth: compact ? 180 : 280, maxWidth: .infinity, maxHeight: .infinity)
            .background(compact ? AnyShapeStyle(.clear) : AnyShapeStyle(PaperPalette.preview))
        }
    }

    private func recordList(_ clips: [Clip], chosen: UUID?, head: HistoryHead?) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 3) {
                    ForEach(clips) { clip in
                        let isSelected = selecting ? selection.contains(clip.id) : chosen == clip.id
                        Button { activate(clip.id, visible: clips) } label: {
                            clipRow(clip, isSelected: isSelected)
                        }
                        .buttonStyle(RowStyle(selected: isSelected, radius: 9))
                        .disabled(batchBusy)
                        .accessibilityValue(selecting ? L(selection.contains(clip.id) ? "已选择" : "未选择") : "")
                        .simultaneousGesture(TapGesture(count: 2).onEnded { if !selecting { model.copy(clip) } })
                        .onHover { hover in
                            if hover { hoveredRow = clip.id }
                            else if hoveredRow == clip.id { hoveredRow = nil }
                        }
                        .contextMenu { context(clip) }
                        .modifier(ClipReordering(model: model, id: clip.id, scope: selecting ? nil : scope, owner: orderListID))
                        .id(clip.id)
                    }
                }
                .padding(.horizontal, compact ? 6 : 10)
                .padding(.vertical, compact ? 6 : 6)
            }
            .onChange(of: selected) { _, id in if let id { proxy.scrollTo(id, anchor: .center) } }
            .onChange(of: head) { _, _ in
                if query.isEmpty && kind == nil { revealHistory(clips, proxy: proxy, anchor: .top) }
            }
            .onChange(of: displayRequest) { _, _ in revealHistory(clips, proxy: proxy, anchor: .top) }
        }
    }

    private var unavailable: some View {
        Group {
            if searching {
                ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if !model.ready {
                VStack(spacing: 12) {
                    if let failure = model.loadFailure {
                        SystemIconTile(symbol: "exclamationmark.shield.fill",
                                       colors: [PaperPalette.warning, PaperPalette.warning.opacity(0.8)],
                                       size: 44, iconSize: 20, radius: 11)
                        Text(failure).multilineTextAlignment(.center)
                    } else {
                        ProgressView().controlSize(.regular)
                        Text(L("正在读取本地资料…")).foregroundStyle(PaperPalette.subdued)
                    }
                }
                .font(.system(size: 12.5))
                .padding(20)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else { empty }
        }
        .foregroundStyle(PaperPalette.ink)
    }

    private func counter(_ count: Int) -> some View {
        HStack(spacing: 8) {
            Text(Localization.itemCount(count, language: model.displayLanguage))
                .monospacedDigit()
            Spacer(minLength: 4)
            if compact {
                if model.notice.isEmpty {
                    HStack(spacing: 8) {
                        keyHint(cardsFocused && model.state.preferences.horizontal ? "←→" : "↑↓", "选择")
                        keyHint(selecting ? "Space" : "↩", selecting ? "选择" : "拷贝")
                        keyHint("Esc", selecting ? "完成" : "收起")
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(selecting ? L("选择") + " · Space · Esc " + L("完成") : L("↑↓ 选择 · ↩ 拷贝 · Esc 收起").replacingOccurrences(of: "↑↓", with: cardsFocused && model.state.preferences.horizontal ? "←→" : "↑↓"))
                } else {
                    HStack(spacing: 4) {
                        Image(systemName: "checkmark.circle.fill").font(.system(size: 10.5))
                        Text(model.notice).fontWeight(.semibold)
                    }
                    .foregroundStyle(PaperPalette.positive)
                }
            }
        }
        .font(.system(size: 10.5))
        .foregroundStyle(PaperPalette.subdued)
        .lineLimit(1)
        .padding(.horizontal, compact ? 12 : 14)
        .frame(height: compact ? 31 : 28)
        .background(compact ? PaperPalette.capsule.opacity(0.5) : .clear)
        .overlay(alignment: .top) {
            if compact { HairlineDivider() }
        }
    }

    private func keyHint(_ key: String, _ action: String) -> some View {
        HStack(spacing: 4) {
            SparkleKeycap(text: key)
            Text(L(action)).font(.system(size: 10.5))
        }
    }

    private func prepareForDisplay() {
        endSelection()
        query = ""; selected = nil
        if compact { searchFocused = true }
        displayRequest = UUID()
    }

    private func revealHistory(_ clips: [Clip], proxy: ScrollViewProxy, anchor: UnitPoint) {
        guard page == .history, let first = clips.first else { return }
        selected = nil
        proxy.scrollTo(first.id, anchor: anchor)
    }

    func resetMissingGroup() {
        if let group, !group.isEmpty, let scope, !model.state.groups(scope).contains(group) { self.group = nil }
    }

    var header: some View {
        VStack(alignment: .leading, spacing: compact ? 6 : 8) {
            if !compact {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        heading
                        Spacer(minLength: 4)
                        ShortcutHint(model: model)
                    }
                    VStack(alignment: .leading, spacing: 4) { heading; ShortcutHint(model: model) }
                }
                Text(L(subtitle))
                    .font(.system(size: 11))
                    .foregroundStyle(PaperPalette.subdued)
                    .lineLimit(2)
                    .padding(.bottom, 2)
                HStack(spacing: 6) {
                    searchField
                    if page == .phrases { newPhraseMenu }
                }
                ViewThatFits(in: .horizontal) {
                    typeFilters.fixedSize()
                    filterBar(showsSymbols: false)
                }
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        searchField.frame(minWidth: 150)
                        if page == .phrases { newPhraseMenu }
                        typeFilters.fixedSize()
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) { searchField; if page == .phrases { newPhraseMenu } }
                        typeFilters
                    }
                }
            }

            if let scope {
                if compact {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 8) {
                            groupPicker(scope)
                            if selecting {
                                Spacer(minLength: 0)
                                selectionToggle; selectionCount; selectAllButton
                                batchMoveMenu(scope); batchDeleteButton
                            } else {
                                restoreOrder(scope); Spacer(minLength: 0); selectionToggle
                            }
                        }
                        VStack(alignment: .leading, spacing: 6) { groupPicker(scope); batchToolbar }
                    }
                } else {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 6) {
                            groupPicker(scope)
                            Spacer(minLength: 0)
                            if !selecting { restoreOrder(scope) }
                            selectionToggle
                        }
                        VStack(alignment: .leading, spacing: 6) {
                            groupPicker(scope)
                            HStack(spacing: 6) {
                                if !selecting { restoreOrder(scope) }
                                selectionToggle
                            }
                        }
                    }
                    if selecting { batchSelectionControls(scope) }
                }
            }
        }
        .disabled(batchBusy)
        .padding(.horizontal, 12)
        .padding(.top, compact ? 8 : 14)
        .padding(.bottom, compact ? 6 : 8)
    }

    private func endSelection() {
        selecting = false; selection.removeAll(); selectionAnchor = nil
    }

    private func select(_ id: UUID) {
        guard !batchBusy else { return }
        if !selection.insert(id).inserted { selection.remove(id) }
        selectionAnchor = id
    }

    private func activate(_ id: UUID, visible: [Clip]) {
        guard !batchBusy, !model.suppressReorderClick else { return }
        selected = id; searchFocused = false
        if compact && model.state.preferences.horizontal { cardsFocused = true }
        if selecting {
            if NSEvent.modifierFlags.contains(.shift), let anchor = selectionAnchor,
               let from = visible.firstIndex(where: { $0.id == anchor }), let to = visible.firstIndex(where: { $0.id == id }) {
                selection.formUnion(visible[min(from, to)...max(from, to)].map(\.id))
            } else { select(id) }
        }
    }

    private func selectionMark(_ id: UUID) -> some View {
        Image(systemName: selection.contains(id) ? "checkmark.circle.fill" : "circle")
            .font(.system(size: 15, weight: .medium))
            .foregroundStyle(selection.contains(id) ? PaperPalette.accent : PaperPalette.tertiary)
            .accessibilityHidden(true)
    }

    private func batchSummary(clips: [Clip]) -> some View {
        let visible = Set(clips.map(\.id))
        return VStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(PaperPalette.selection)
                    .frame(width: 64, height: 64)
                Image(systemName: "checklist.checked")
                    .font(.system(size: 26, weight: .medium))
                    .foregroundStyle(PaperPalette.accent)
            }
            VStack(spacing: 5) {
                Text(Localization.itemCount(selection.count, language: model.displayLanguage))
                    .font(.system(size: 18, weight: .semibold))
                    .monospacedDigit()
                Text(L("点选条目，可按住 Shift 连选。全选仅作用于当前筛选结果。"))
                    .font(.system(size: 12))
                    .foregroundStyle(PaperPalette.subdued)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 280)
            }
            if let scope {
                HStack(spacing: 8) {
                    Button(L(!visible.isEmpty && selection == visible ? "取消全选" : "全选")) {
                        if selection == visible { selection.removeAll() } else { selection = visible }
                    }
                    .buttonStyle(PaperButton(height: 28, padding: 11))
                    .disabled(visible.isEmpty)

                    batchMoveMenu(scope)

                    Button(role: .destructive) { batchDeletion = selection } label: {
                        Label(L("删除选中"), systemImage: "trash")
                    }
                    .buttonStyle(DestructiveButton())
                    .disabled(selection.isEmpty)
                }
                .padding(.top, 4)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var selectionToggle: some View {
        Button {
            model.clipDragCoordinator.cancel()
            if selecting { endSelection() } else { selecting = true; searchFocused = false }
        } label: { Label(L(selecting ? "完成" : "多选"), systemImage: selecting ? "checkmark" : "checklist") }
            .buttonStyle(PaperButton(primary: selecting, height: 24, padding: 8, radius: 6))
            .fixedSize()
    }

    private var selectionCount: some View {
        Text(Localization.itemCount(selection.count, language: model.displayLanguage))
            .font(.system(size: 11, weight: .semibold))
            .monospacedDigit()
            .foregroundStyle(PaperPalette.accent)
            .lineLimit(1)
            .fixedSize()
    }

    private var selectAllButton: some View {
        let visible = Set(clips.map(\.id))
        return Button(L(!visible.isEmpty && selection == visible ? "取消全选" : "全选")) {
            if selection == visible { selection.removeAll() } else { selection = visible }
        }.buttonStyle(PaperButton(height: 24, padding: 8, radius: 6)).disabled(visible.isEmpty).fixedSize()
    }

    private func batchMoveMenu(_ scope: GroupScope) -> some View {
        Menu {
            Button(L("未分组")) { moveSelection(to: "", scope: scope) }
            ForEach(model.state.groups(scope), id: \.self) { name in
                Button(name) { moveSelection(to: name, scope: scope) }
            }
        } label: {
            if compact { Image(systemName: "folder").frame(width: 20) }
            else { Label(L("移动至分组"), systemImage: "folder") }
        }
        .menuStyle(.borderlessButton)
        .padding(.horizontal, compact ? 4 : 8)
        .frame(height: compact ? 24 : 28)
        .background(PaperPalette.capsule, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        .hairlineBorder(7)
        .fixedSize()
        .disabled(selection.isEmpty)
        .help(L("移动至分组"))
        .accessibilityLabel(L("移动至分组"))
    }

    private var batchDeleteButton: some View {
        Button(role: .destructive) { batchDeletion = selection } label: {
            if compact { Image(systemName: "trash") }
            else {
                ViewThatFits(in: .horizontal) {
                    Label(L("删除选中"), systemImage: "trash").fixedSize()
                    Image(systemName: "trash")
                }
            }
        }
        .buttonStyle(DestructiveButton())
        .disabled(selection.isEmpty)
        .help(L("删除选中"))
        .accessibilityLabel(L("删除选中"))
    }

    private func batchSelectionControls(_ scope: GroupScope) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                selectionCount
                Spacer(minLength: 0)
                selectAllButton
            }
            HStack(spacing: 6) {
                batchMoveMenu(scope)
                Spacer(minLength: 0)
                batchDeleteButton
            }
            .font(.system(size: 11))
        }
        .padding(8)
        .background(PaperPalette.capsule, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .hairlineBorder(9)
    }

    private var batchToolbar: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                selectionToggle
                if selecting { selectionCount; Spacer(minLength: 0); selectAllButton }
            }
            if selecting, let scope {
                HStack(spacing: 6) { batchMoveMenu(scope); Spacer(minLength: 0); batchDeleteButton }
                    .font(.system(size: 11))
            }
        }
    }

    private func moveSelection(to name: String, scope: GroupScope) {
        let ids = selection
        batchBusy = true
        model.move(ids, to: name, scope: scope) { saved in
            batchBusy = false
            if saved { selection.subtract(ids) }
        }
    }

    private var heading: some View {
        Text(L(page.rawValue))
            .font(.system(size: model.displayLanguage.hasPrefix("zh") ? 22 : 20, weight: .bold))
            .tracking(-0.4)
            .foregroundStyle(PaperPalette.ink)
            .fixedSize()
    }

    private var searchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(searchFocused ? PaperPalette.accent : PaperPalette.subdued)
            TextField(L("搜索内容、来源或分组"), text: $query,
                      prompt: Text(L("搜索内容、来源或分组")).foregroundStyle(PaperPalette.tertiary))
                .textFieldStyle(.plain)
                .focused($searchFocused)
                .onSubmit { if !selecting, let clip = chosen { model.copy(clip) } }
            if !query.isEmpty {
                Button { query = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 12))
                }
                .buttonStyle(.plain)
                .foregroundStyle(PaperPalette.subdued)
                .accessibilityLabel(L("清除搜索"))
            }
        }
        .font(.system(size: 12))
        .foregroundStyle(PaperPalette.ink)
        .padding(.horizontal, 9)
        .frame(height: compact ? 30 : 32)
        .background(PaperPalette.field.opacity(0.85), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(searchFocused ? PaperPalette.accent : PaperPalette.line, lineWidth: searchFocused ? 1.5 : 0.75)
        }
        .shadow(color: searchFocused ? PaperPalette.accent.opacity(0.14) : .clear, radius: 4, y: 1)
    }

    private var typeFilters: some View {
        filterBar(showsSymbols: true)
    }

    private func filterBar(showsSymbols: Bool) -> some View {
        HStack(spacing: 3) {
            filter(L("全部"), value: nil, showsSymbol: false)
            ForEach(ClipKind.allCases, id: \.self) {
                filter(kindTitle($0), value: $0, showsSymbol: showsSymbols)
            }
        }
    }

    private func groupPicker(_ scope: GroupScope) -> some View {
        HStack(spacing: 4) {
            Picker(L("分组"), selection: $group) {
                Text(L("所有分组")).tag(String?.none)
                Text(L("未分组")).tag(Optional(""))
                ForEach(model.state.groups(scope), id: \.self) { Text($0).tag(Optional($0)) }
            }
            .labelsHidden()
            .controlSize(.small)
            .frame(maxWidth: compact ? 114 : 122)

            Button { manageGroups = true } label: {
                Image(systemName: "folder.badge.gearshape")
                    .font(.system(size: 11.5))
            }
            .buttonStyle(PaperButton(height: 24, padding: 6, radius: 6))
            .help(L("管理分组"))
            .accessibilityLabel(L("管理分组"))
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private func restoreOrder(_ scope: GroupScope) -> some View {
        Button { model.restoreDefaultOrder(scope) } label: {
            if compact {
                Image(systemName: "arrow.counterclockwise")
            } else {
                ViewThatFits(in: .horizontal) {
                    Label(L("恢复默认排序"), systemImage: "arrow.counterclockwise").fixedSize()
                    Image(systemName: "arrow.counterclockwise")
                }
            }
        }
        .buttonStyle(PaperButton(quiet: true, height: 24, padding: 6, radius: 6))
        .help(L("恢复默认排序"))
        .accessibilityLabel(L("恢复默认排序"))
        .disabled(!model.ready || model.preview || (scope == .phrases ? model.state.phraseOrder : model.state.favoriteOrder).isEmpty)
    }

    var newPhraseMenu: some View {
        Menu {
            Button { editing = nil; editor = true } label: {
                Label(L("新建文本用语"), systemImage: "text.badge.plus")
            }
            Button { model.addFile(group: group ?? "") } label: {
                Label(L("添加文件用语"), systemImage: "doc.badge.plus")
            }
        } label: {
            Group {
                if compact {
                    Label(L("新建用语"), systemImage: "plus")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(PaperPalette.primaryInk)
                } else {
                    Image(systemName: "plus")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(PaperPalette.primaryInk)
                        .frame(width: 24, height: 24)
                }
            }
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .tint(PaperPalette.primaryInk)
        .padding(.horizontal, compact ? 10 : 4)
        .frame(height: compact ? 30 : 32)
        .background(PaperPalette.primaryFill, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(Color.white.opacity(0.2), lineWidth: 0.75)
        }
        .shadow(color: PaperPalette.accent.opacity(0.22), radius: 5, y: 2)
        .fixedSize()
        .help(L("新建用语"))
        .accessibilityLabel(L("新建用语"))
    }

    func filter(_ title: String, value: ClipKind?, showsSymbol: Bool) -> some View {
        let isSelected = kind == value
        return Button {
            if reduceMotion {
                kind = value
            } else {
                withAnimation(.easeOut(duration: 0.16)) { kind = value }
            }
        } label: {
            HStack(spacing: 3.5) {
                if showsSymbol, let value {
                    Image(systemName: symbol(value))
                        .font(.system(size: 10))
                        .foregroundStyle(isSelected ? PaperPalette.kind(value.rawValue).ink : PaperPalette.subdued)
                        .accessibilityHidden(true)
                }
                Text(title).lineLimit(1).minimumScaleFactor(0.84)
            }
            .font(.system(size: 10.5, weight: isSelected ? .semibold : .medium))
            .foregroundStyle(isSelected ? PaperPalette.ink : PaperPalette.subdued)
            .padding(.horizontal, compact ? 7 : 7)
            .frame(height: 24)
            .background {
                if isSelected {
                    Capsule()
                        .fill(PaperPalette.raised)
                        .shadow(color: .black.opacity(0.06), radius: 2, y: 1)
                        .overlay { Capsule().strokeBorder(PaperPalette.line, lineWidth: 0.6) }
                } else if compact {
                    Capsule().fill(PaperPalette.capsule)
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    var subtitle: String {
        switch page {
        case .favorites: "值得留下的，随时找回。"
        case .phrases: "常用的话，不必一遍遍输入。"
        default: "留住刚刚拷贝的，也找回之前需要的。"
        }
    }

    var empty: some View {
        VStack(spacing: compact ? 10 : 12) {
            ZStack {
                Circle()
                    .fill(PaperPalette.selection)
                    .frame(width: compact ? 48 : 64, height: compact ? 48 : 64)
                Image(systemName: query.isEmpty ? page.symbol : "magnifyingglass")
                    .font(.system(size: compact ? 20 : 26, weight: .light))
                    .foregroundStyle(PaperPalette.accent)
            }
            .accessibilityHidden(true)

            VStack(spacing: 4) {
                Text(L(query.isEmpty ? emptyTitle : "没有找到匹配内容"))
                    .font(.system(size: compact ? 13.5 : 15.5, weight: .semibold))
                    .foregroundStyle(PaperPalette.ink)
                Text(L(query.isEmpty ? emptyDescription : "试试其他关键词，或调整分类。"))
                    .font(.system(size: compact ? 11 : 12))
                    .foregroundStyle(PaperPalette.subdued)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 300)
            }

            if page == .history && !model.isRecording && query.isEmpty {
                Button { model.setRecording(true) } label: {
                    Label(L("开始记录"), systemImage: "play.fill")
                }
                .buttonStyle(PaperButton(primary: true, height: 30, padding: 14))
                .padding(.top, 2)
            }
            if page == .phrases && query.isEmpty {
                Button { editing = nil; editor = true } label: {
                    Label(L("新建用语"), systemImage: "plus")
                }
                .buttonStyle(PaperButton(primary: true, height: 30, padding: 14))
                .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(compact ? 12 : 20)
    }

    var emptyTitle: String {
        if kind != nil || group != nil { return "这个分类还没有内容" }
        switch page {
        case .favorites: return "把常用内容，留在手边"
        case .phrases: return "从一句常用的话开始"
        default: return "从下一次拷贝开始"
        }
    }

    var emptyDescription: String {
        if kind != nil || group != nil { return "试试其他关键词，或调整分类。" }
        switch page {
        case .favorites: return "在记录中点击星标，稍后就能在这里找到。"
        case .phrases: return "保存文字、图片或文件，按分组快速取用。"
        default: return "开启后，你拷贝的文字、链接、图片和文件会出现在这里。所有内容仅保存在本机。"
        }
    }

    private func rowSubtitle(_ clip: Clip) -> String {
        guard let scope else { return clip.source }
        let assigned = scope == .favorites ? clip.favoriteGroup : clip.group
        return assigned.isEmpty ? L("未分组") : assigned
    }

    func clipRow(_ clip: Clip, isSelected: Bool = false) -> some View {
        let tint = PaperPalette.kind(clip.kind.rawValue)
        let fullTitle = title(clip)
        let rowTitle = fullTitle.split(whereSeparator: \.isNewline).first.map(String.init) ?? fullTitle
        let isHovered = hoveredRow == clip.id && !selecting && !compact

        return HStack(spacing: compact ? 7 : 9) {
            if selecting { selectionMark(clip.id) }

            ZStack {
                RoundedRectangle(cornerRadius: 7.5, style: .continuous)
                    .fill(tint.fill)
                if clip.kind == .image {
                    ClipThumbnail(model: model, clip: clip) { preview in
                        if let preview {
                            Image(nsImage: preview.thumbnail).resizable().scaledToFill()
                        } else { Image(systemName: symbol(clip.kind)).foregroundStyle(tint.ink) }
                    }
                } else {
                    Image(systemName: symbol(clip.kind))
                        .font(.system(size: compact ? 12.5 : 14.5, weight: .medium))
                        .foregroundStyle(tint.ink)
                }
            }
            .frame(width: compact ? 28 : 34, height: compact ? 28 : 34)
            .clipShape(RoundedRectangle(cornerRadius: 7.5, style: .continuous))
            .hairlineBorder(7.5, color: tint.ink.opacity(0.18))
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2.5) {
                Text(rowTitle)
                    .font(.system(size: compact ? 11.5 : 12.5, weight: isSelected ? .semibold : .medium))
                    .foregroundStyle(PaperPalette.ink)
                    .lineLimit(1)
                    .accessibilityLabel(fullTitle)
                Text(rowSubtitle(clip))
                    .font(.system(size: compact ? 9.5 : 10.5))
                    .foregroundStyle(PaperPalette.subdued)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if isHovered {
                HStack(spacing: 3) {
                    Button { model.toggleFavorite(clip.id) } label: {
                        Image(systemName: clip.favorite ? "star.fill" : "star")
                            .font(.system(size: 11))
                            .foregroundStyle(clip.favorite ? PaperPalette.warning : PaperPalette.subdued)
                            .frame(width: 22, height: 22)
                            .background(PaperPalette.capsule, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .help(L(clip.favorite ? "取消收藏" : "收藏"))

                    Button { model.copy(clip) } label: {
                        Image(systemName: "doc.on.doc")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(PaperPalette.accent)
                            .frame(width: 22, height: 22)
                            .background(PaperPalette.selection, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .help(L("拷贝"))
                }
                .transition(.opacity)
            } else {
                VStack(alignment: .trailing, spacing: 3) {
                    if clip.favorite {
                        Image(systemName: "star.fill")
                            .font(.system(size: 9))
                            .foregroundStyle(PaperPalette.warning)
                    }
                    Spacer(minLength: 0)
                    RelativeClipTime(date: clip.lastUsed, language: model.displayLanguage)
                        .font(.system(size: compact ? 9 : 10))
                        .foregroundStyle(PaperPalette.tertiary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.79)
                }
                .frame(maxWidth: compact ? 52 : 68)
            }
        }
        .padding(.horizontal, compact ? 6 : 8)
        .padding(.vertical, 4)
        .frame(height: compact ? 40 : scope == nil ? 48 : 46)
    }

    private func horizontalList(_ clips: [Clip], chosen: UUID?, head: HistoryHead?) -> some View {
        GeometryReader { proxy in
            let cardWidth: CGFloat = proxy.size.width < 760 ? 162 : 186
            let cardHeight = max(1, min(160, proxy.size.height - 12))
            ScrollViewReader { scroll in
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: 10) {
                        ForEach(clips) { clip in
                            Group {
                                if selecting {
                                    Button { activate(clip.id, visible: clips) } label: {
                                        horizontalCard(clip, selected: selection.contains(clip.id), size: CGSize(width: cardWidth, height: cardHeight))
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(batchBusy)
                                    .accessibilityLabel(title(clip))
                                    .accessibilityValue(L(selection.contains(clip.id) ? "已选择" : "未选择"))
                                } else {
                                    horizontalCard(clip, selected: chosen == clip.id, size: CGSize(width: cardWidth, height: cardHeight))
                                        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                        .onTapGesture(count: 2) { model.copy(clip) }
                                        .onTapGesture { activate(clip.id, visible: clips) }
                                        .contextMenu { context(clip) }
                                        .modifier(ClipReordering(model: model, id: clip.id, scope: scope, owner: orderListID, horizontal: true))
                                }
                            }
                            .id(clip.id)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                }
                .focusable()
                .focused($cardsFocused)
                .onChange(of: selected) { _, id in if let id { scroll.scrollTo(id, anchor: .center) } }
                .onChange(of: head) { _, _ in
                    if query.isEmpty && kind == nil { revealHistory(clips, proxy: scroll, anchor: .leading) }
                }
                .onChange(of: displayRequest) { _, _ in revealHistory(clips, proxy: scroll, anchor: .leading) }
            }
        }
    }

    private func horizontalCard(_ clip: Clip, selected: Bool, size: CGSize) -> some View {
        let tint = PaperPalette.kind(clip.kind.rawValue)
        let isHovered = hoveredCard == clip.id

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                if selecting { selectionMark(clip.id) }
                HStack(spacing: 4) {
                    Image(systemName: symbol(clip.kind))
                        .font(.system(size: 9.5, weight: .semibold))
                    Text(kindTitle(clip.kind))
                        .font(.system(size: 10, weight: .semibold))
                        .lineLimit(1)
                }
                .foregroundStyle(tint.ink)
                .padding(.horizontal, 6)
                .padding(.vertical, 2.5)
                .background(tint.fill, in: Capsule())

                Spacer(minLength: 2)
                if clip.favorite {
                    Image(systemName: "star.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(PaperPalette.warning)
                }
            }

            cardPreview(clip, tint: tint.ink)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

            HStack(spacing: 4) {
                Text(rowSubtitle(clip))
                    .lineLimit(1)
                    .font(.system(size: 10))
                    .foregroundStyle(PaperPalette.subdued)
                Spacer(minLength: 2)
                if !selecting {
                    Button { model.copy(clip) } label: {
                        Label(L("拷贝"), systemImage: "doc.on.doc")
                            .font(.system(size: 10.5, weight: .medium))
                            .lineLimit(1)
                    }
                    .buttonStyle(PaperButton(primary: selected, height: 22, padding: 7, radius: 6))
                    .fixedSize()
                }
            }
        }
        .padding(10)
        .frame(width: size.width, height: size.height)
        .background(PaperPalette.raised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(alignment: .top) {
            Capsule()
                .fill(tint.ink.opacity(selected ? 0.9 : 0.35))
                .frame(width: 36, height: 2.5)
                .padding(.top, 1)
                .allowsHitTesting(false)
        }
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(selected ? PaperPalette.accent : (isHovered ? PaperPalette.strongLine : PaperPalette.line),
                              lineWidth: selected ? 1.5 : 0.75)
        }
        .shadow(color: selected ? PaperPalette.accent.opacity(0.18) : .black.opacity(isHovered ? 0.10 : 0.05),
                radius: selected ? 8 : (isHovered ? 6 : 3), y: selected ? 3 : 2)
        .scaleEffect((isHovered || selected) && !reduceMotion ? 1.01 : 1)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: isHovered)
        .onHover { hover in
            if hover { hoveredCard = clip.id }
            else if hoveredCard == clip.id { hoveredCard = nil }
        }
    }

    @ViewBuilder private func cardPreview(_ clip: Clip, tint: Color) -> some View {
        switch clip.kind {
        case .image:
            ClipThumbnail(model: model, clip: clip) { preview in
                if let image = preview?.thumbnail {
                    GeometryReader { proxy in
                        ZStack {
                            CheckerboardBackdrop(cellSize: 8)
                            Image(nsImage: image)
                                .resizable()
                                .scaledToFit()
                                .padding(3)
                        }
                        .frame(width: proxy.size.width, height: proxy.size.height)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .hairlineBorder(7)
                } else {
                    Text(title(clip)).lineLimit(2).font(.system(size: 12))
                }
            }
        case .text:
            VStack(alignment: .leading, spacing: 4) {
                Text(clip.isPhrase ? title(clip) : String(clip.text.prefix(while: { !$0.isNewline })))
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(PaperPalette.ink)
                    .lineLimit(2)
                if let summary = clip.isPhrase ? clip.text.split(whereSeparator: \.isNewline).first
                    : clip.text.split(whereSeparator: \.isNewline).dropFirst().first {
                    Text(String(summary))
                        .font(.system(size: 10.5))
                        .foregroundStyle(PaperPalette.subdued)
                        .lineLimit(2)
                }
            }
            .padding(.top, 2)
        case .link:
            VStack(alignment: .leading, spacing: 4) {
                Text(title(clip))
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(tint)
                    .lineLimit(3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(7)
                    .background(tint.opacity(0.08), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            }
        case .file:
            HStack(spacing: 7) {
                Image(systemName: "doc.fill")
                    .font(.system(size: 18))
                    .foregroundStyle(tint)
                Text(title(clip))
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(PaperPalette.ink)
                    .lineLimit(2)
            }
            .padding(7)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(tint.opacity(0.06), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
    }

    func detail(_ clip: Clip) -> some View {
        let tint = PaperPalette.kind(clip.kind.rawValue)
        let assignedGroup = page == .favorites ? clip.favoriteGroup : (clip.isPhrase ? clip.group : "")
        let copied = !model.notice.isEmpty && model.copiedClipID == clip.id

        return VStack(alignment: .leading, spacing: compact ? 8 : 12) {
            // Inspector Header
            HStack(spacing: 8) {
                HStack(spacing: 5) {
                    Image(systemName: symbol(clip.kind))
                        .font(.system(size: 10.5, weight: .semibold))
                    Text(kindTitle(clip.kind))
                        .font(.system(size: 11, weight: .semibold))
                }
                .foregroundStyle(tint.ink)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(tint.fill, in: Capsule())

                if !assignedGroup.isEmpty {
                    Label(assignedGroup, systemImage: "folder")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(PaperPalette.subdued)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3.5)
                        .background(PaperPalette.capsule, in: Capsule())
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                Button { model.toggleFavorite(clip.id) } label: {
                    Image(systemName: clip.favorite ? "star.fill" : "star")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(clip.favorite ? PaperPalette.warning : PaperPalette.subdued)
                }
                .buttonStyle(ToolbarIconStyle(active: false, size: 28))
                .help(L(clip.favorite ? "取消收藏" : "收藏"))
                .accessibilityLabel(L(clip.favorite ? "取消收藏" : "收藏"))

                Menu { context(clip) } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(PaperPalette.subdued)
                        .frame(width: 28, height: 28)
                        .background(PaperPalette.capsule, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help(L("更多操作"))
                .accessibilityLabel(L("更多操作"))
            }
            .frame(minHeight: 30)

            // Inspector Stage
            preview(clip, tint: tint.ink)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            // Metadata & Primary Action Bar
            VStack(alignment: .leading, spacing: compact ? 6 : 8) {
                HStack(spacing: 6) {
                    Text(clip.source)
                        .fontWeight(.medium)
                        .foregroundStyle(PaperPalette.ink.opacity(0.8))
                    Text("·")
                    Text(clip.createdAt.formatted(
                        Date.FormatStyle(date: .abbreviated, time: .shortened).locale(Locale(identifier: model.displayLanguage))))
                }
                .font(.system(size: compact ? 10 : 11))
                .foregroundStyle(PaperPalette.subdued)
                .lineLimit(1)

                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        copyButtons(clip, copied: copied)
                        Spacer(minLength: 4)
                        if !compact {
                            Text(L("拷贝后，回到原应用按 ⌘V 粘贴。"))
                                .font(.system(size: 10.5))
                                .foregroundStyle(PaperPalette.tertiary)
                                .lineLimit(1)
                        }
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 8) { copyButtons(clip, copied: copied) }
                        if !compact {
                            Text(L("拷贝后，回到原应用按 ⌘V 粘贴。"))
                                .font(.system(size: 10.5))
                                .foregroundStyle(PaperPalette.tertiary)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, compact ? 12 : 18)
        .padding(.top, compact ? 10 : 14)
        .padding(.bottom, compact ? 12 : 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder private func preview(_ clip: Clip, tint: Color) -> some View {
        if clip.kind == .image {
            ClipThumbnail(model: model, clip: clip) { preview in
                if let preview {
                    ZStack(alignment: .bottomTrailing) {
                        CheckerboardBackdrop(cellSize: 12)
                            .background(PaperPalette.raised)
                        Image(nsImage: preview.thumbnail)
                            .resizable()
                            .scaledToFit()
                            .padding(compact ? 10 : 18)
                            .shadow(color: .black.opacity(0.14), radius: 10, y: 4)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)

                        if let size = preview.pixelSize {
                            Text(verbatim: "\(Int(size.width)) × \(Int(size.height))")
                                .font(.system(size: 10, weight: .medium, design: .monospaced))
                                .foregroundStyle(PaperPalette.subdued)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(.regularMaterial, in: Capsule())
                                .hairlineBorder(10)
                                .padding(10)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .hairlineBorder(14)
                    .shadow(color: .black.opacity(0.06), radius: 8, y: 2)
                } else { Image(systemName: "photo").foregroundStyle(PaperPalette.subdued) }
            }
        } else if clip.text.utf16.count > 16_000 {
            VStack(alignment: .leading, spacing: 8) {
                if clip.isPhrase || clip.kind == .file {
                    Text(title(clip))
                        .font(.system(size: compact ? 14 : 17, weight: .semibold))
                        .foregroundStyle(PaperPalette.paperInk)
                        .lineLimit(2)
                        .padding(.horizontal, 14)
                        .padding(.top, 12)
                }
                LongTextPreview(text: clip.text, fontSize: compact ? 12 : 13,
                                copySelection: { model.copySelection($0) })
            }
            .background(PaperPalette.paperBackground, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .hairlineBorder(14)
            .shadow(color: .black.opacity(0.06), radius: 8, y: 2)
        } else {
            VStack(alignment: .leading, spacing: 0) {
                if clip.kind == .link, let host = URL(string: clip.text.trimmingCharacters(in: .whitespacesAndNewlines))?.host {
                    HStack(spacing: 8) {
                        SystemIconTile(symbol: "globe",
                                       colors: [Color(red: 0.14, green: 0.54, blue: 0.96), Color(red: 0.04, green: 0.40, blue: 0.85)],
                                       size: compact ? 24 : 28, iconSize: compact ? 12 : 14, radius: 7)
                        Text(host)
                            .font(.system(size: compact ? 11.5 : 12.5, weight: .semibold))
                            .foregroundStyle(PaperPalette.ink)
                            .lineLimit(1)
                        Spacer()
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(tint)
                    }
                    .padding(.horizontal, compact ? 12 : 16)
                    .padding(.vertical, compact ? 8 : 11)
                    .background(tint.opacity(0.06))
                    HairlineDivider()
                } else if clip.kind == .file {
                    HStack(spacing: 10) {
                        SystemIconTile(symbol: "doc.fill",
                                       colors: [Color(red: 0.96, green: 0.62, blue: 0.12), Color(red: 0.85, green: 0.45, blue: 0.05)],
                                       size: compact ? 28 : 34, iconSize: compact ? 13 : 16, radius: 8)
                        Text(title(clip))
                            .font(.system(size: compact ? 12.5 : 14, weight: .semibold))
                            .foregroundStyle(PaperPalette.ink)
                            .lineLimit(2)
                        Spacer()
                    }
                    .padding(.horizontal, compact ? 12 : 16)
                    .padding(.vertical, compact ? 9 : 12)
                    .background(tint.opacity(0.06))
                    HairlineDivider()
                }

                GeometryReader { proxy in
                    ScrollView {
                        VStack(spacing: 0) {
                            PaperTextPreview(text: paperText(clip), copySelection: { model.copySelection($0) })
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(.horizontal, compact ? 12 : 18)
                        .padding(.vertical, compact ? 10 : 16)
                        .frame(maxWidth: .infinity, minHeight: proxy.size.height, alignment: .topLeading)
                    }
                }
            }
            .background(PaperPalette.paperBackground, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .hairlineBorder(14)
            .shadow(color: .black.opacity(0.05), radius: 8, y: 2)
        }
    }

    private func nativePaperHeading(size: CGFloat) -> NSFont {
        if model.displayLanguage.hasPrefix("zh"), let font = NSFont(name: "PingFangSC-Semibold", size: size) { return font }
        return NSFont.systemFont(ofSize: size, weight: .semibold)
    }

    private func paperText(_ clip: Clip) -> NSAttributedString {
        let ink = NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
                ? NSColor(srgbRed: 0.95, green: 0.95, blue: 0.97, alpha: 1)
                : NSColor(srgbRed: 0.09, green: 0.09, blue: 0.11, alpha: 1)
        }
        let subdued = NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
                ? NSColor(srgbRed: 0.78, green: 0.78, blue: 0.82, alpha: 1)
                : NSColor(srgbRed: 0.28, green: 0.28, blue: 0.32, alpha: 1)
        }
        let linkColor = NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
                ? NSColor(srgbRed: 0.32, green: 0.65, blue: 1.0, alpha: 1)
                : NSColor(srgbRed: 0.0, green: 0.44, blue: 0.88, alpha: 1)
        }

        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = compact ? 3.5 : 5
        let baseFont: NSFont = clip.kind == .file
            ? NSFont.monospacedSystemFont(ofSize: compact ? 10.5 : 12, weight: .regular)
            : NSFont.systemFont(ofSize: compact ? 11.5 : 13.5)

        let result = NSMutableAttributedString(string: clip.text, attributes: [
            .font: baseFont,
            .foregroundColor: subdued,
            .paragraphStyle: paragraph
        ])

        if !clip.isPhrase && clip.kind == .text,
           let breakIndex = clip.text.firstIndex(where: \.isNewline),
           (1...28).contains(clip.text.distance(from: clip.text.startIndex, to: breakIndex)) {
            let range = NSRange(clip.text.startIndex..<breakIndex, in: clip.text)
            let heading = paragraph.mutableCopy() as! NSMutableParagraphStyle
            heading.lineBreakStrategy = .pushOut
            heading.paragraphSpacing = compact ? 4 : 7
            result.addAttributes([
                .font: nativePaperHeading(size: compact ? 16 : 22),
                .foregroundColor: ink,
                .paragraphStyle: heading
            ], range: range)
        } else if !clip.isPhrase && clip.kind == .link && !clip.text.contains(where: \.isNewline) && clip.text.count <= 96 {
            result.addAttributes([
                .font: NSFont.systemFont(ofSize: compact ? 13 : 16, weight: .medium),
                .foregroundColor: linkColor
            ], range: NSRange(location: 0, length: result.length))
        }

        if clip.isPhrase {
            let heading = NSMutableParagraphStyle()
            heading.paragraphSpacing = clip.text.isEmpty ? 0 : (compact ? 5 : 8)
            heading.lineBreakStrategy = .pushOut
            let font = clip.kind == .text ? nativePaperHeading(size: compact ? 15 : 20) : NSFont.systemFont(ofSize: compact ? 13 : 17, weight: .semibold)
            let titleAttr = NSMutableAttributedString(
                string: title(clip) + (clip.text.isEmpty ? "" : "\n"),
                attributes: [.font: font, .foregroundColor: ink, .paragraphStyle: heading]
            )
            titleAttr.append(result)
            return titleAttr
        }
        return result
    }

    @ViewBuilder func copyButtons(_ clip: Clip, copied: Bool = false) -> some View {
        Button { model.copy(clip) } label: {
            Label(L("拷贝"), systemImage: copied ? "checkmark" : "doc.on.doc")
        }
        .buttonStyle(PaperButton(primary: true, height: compact ? 28 : 32, padding: 14, radius: 8))

        if !clip.text.isEmpty && clip.kind != .file {
            Button(L("拷贝为纯文本")) { model.copy(clip, mode: .plainText) }
                .buttonStyle(PaperButton(height: compact ? 28 : 32, padding: 11, radius: 8))
        }
    }

    @ViewBuilder func context(_ clip: Clip) -> some View {
        if !selecting {
            Button(L("拷贝")) { model.copy(clip) }
            if !clip.text.isEmpty && clip.kind != .file {
                Button(L("拷贝为纯文本")) { model.copy(clip, mode: .plainText) }
                Button(L("拷贝并去除换行")) { model.copy(clip, mode: .withoutNewlines) }
                Button(L("拷贝并去除空格")) { model.copy(clip, mode: .withoutSpaces) }
            }
            Divider()
            Button(L(clip.favorite ? "取消收藏" : "收藏")) { model.toggleFavorite(clip.id) }
            if !clip.isPhrase { Button(L("保存为快捷用语")) { model.convertToPhrase(clip) } }
            else { Button(L("编辑用语")) { editing = clip; editor = true } }
            if clip.isPhrase { moveMenu(clip, scope: .phrases, title: "移至用语分组") }
            if clip.favorite { moveMenu(clip, scope: .favorites, title: "移至收藏分组") }
            if clip.kind == .file { Button(L("重新选择文件")) { model.addFile(replacing: clip.id) } }
            Divider()
            Button(L("删除"), role: .destructive) { deleting = clip }
        }
    }

    func moveMenu(_ clip: Clip, scope: GroupScope, title: String) -> some View {
        Menu(L(title)) {
            Button(L("未分组")) { model.move(clip.id, to: "", scope: scope) }
            ForEach(model.state.groups(scope), id: \.self) { name in Button(name) { model.move(clip.id, to: name, scope: scope) } }
        }
    }
}

/// The visible selection and the copied range share one native text storage.
final class PreviewTextView: NSTextView {
    var onCopySelection: ((NSAttributedString) -> Void)?
    private var displayedContent: NSAttributedString?
    func display(_ value: NSAttributedString) {
        guard displayedContent?.isEqual(to: value) != true else { return }
        textStorage?.setAttributedString(value)
        displayedContent = NSAttributedString(attributedString: value)
    }
    static func selectedContent(in text: NSTextView) -> NSAttributedString? {
        guard !text.isEditable, !text.isFieldEditor, !text.hasMarkedText(), let storage = text.textStorage else { return nil }
        let selection = NSMutableAttributedString(string: "")
        for value in text.selectedRanges {
            let range = value.rangeValue
            guard range.location != NSNotFound, range.length > 0,
                  range.location <= storage.length, range.length <= storage.length - range.location else { continue }
            if selection.length > 0 { selection.append(NSAttributedString(string: "\n")) }
            selection.append(storage.attributedSubstring(from: range))
        }
        return selection.length > 0 ? selection : nil
    }
    override func copy(_ sender: Any?) {
        if let selection = Self.selectedContent(in: self), let onCopySelection { onCopySelection(selection) }
        else { super.copy(sender) }
    }
}

/// Keeps the paper layout's natural text height and lets its outer scroll view
/// handle scrolling; selection/copy no longer depend on SwiftUI accessibility state.
struct PaperTextPreview: NSViewRepresentable {
    var text: NSAttributedString
    var copySelection: (NSAttributedString) -> Void
    func makeNSView(context: Context) -> PreviewTextView {
        let view = PreviewTextView(frame: .zero)
        view.isEditable = false; view.isSelectable = true; view.isRichText = true
        view.drawsBackground = false; view.textContainerInset = .zero
        view.isVerticallyResizable = true; view.isHorizontallyResizable = false
        view.textContainer?.lineFragmentPadding = 0; view.textContainer?.widthTracksTextView = true
        view.setAccessibilityLabel(L("拷贝内容"))
        updateNSView(view, context: context)
        return view
    }
    func updateNSView(_ view: PreviewTextView, context: Context) {
        view.onCopySelection = copySelection
        view.display(text)
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView view: PreviewTextView, context: Context) -> CGSize? {
        let width = max(1, proposal.width ?? 400)
        guard let container = view.textContainer, let layout = view.layoutManager else { return nil }
        container.containerSize = NSSize(width: width, height: .greatestFiniteMagnitude)
        layout.ensureLayout(for: container)
        return CGSize(width: width, height: ceil(layout.usedRect(for: container).height))
    }
}

/// AppKit lays out long documents on demand instead of making one huge SwiftUI Text.
struct LongTextPreview: NSViewRepresentable {
    var text: String
    var fontSize: CGFloat
    var copySelection: ((NSAttributedString) -> Void)? = nil
    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView(); scroll.hasVerticalScroller = true; scroll.autohidesScrollers = true
        scroll.drawsBackground = false
        let view = PreviewTextView(frame: NSRect(x: 0, y: 0, width: 400, height: 200))
        view.isEditable = false; view.isSelectable = true; view.isRichText = false
        view.isVerticallyResizable = true; view.isHorizontallyResizable = false
        view.autoresizingMask = [.width]; view.textContainerInset = NSSize(width: 14, height: 14)
        view.textContainer?.containerSize = NSSize(width: 400, height: CGFloat.greatestFiniteMagnitude)
        view.textContainer?.widthTracksTextView = true
        view.layoutManager?.allowsNonContiguousLayout = true
        view.setAccessibilityLabel(L("拷贝内容"))
        scroll.documentView = view
        updateNSView(scroll, context: context)
        return scroll
    }
    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let view = scroll.documentView as? NSTextView else { return }
        (view as? PreviewTextView)?.onCopySelection = copySelection
        if view.string != text { view.string = text; view.scrollToBeginningOfDocument(nil) }
        view.font = .systemFont(ofSize: fontSize)
        view.textColor = NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
                ? NSColor(srgbRed: 0.92, green: 0.92, blue: 0.95, alpha: 1)
                : NSColor(srgbRed: 0.12, green: 0.12, blue: 0.15, alpha: 1)
        }
        view.backgroundColor = NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
                ? NSColor(srgbRed: 0.133, green: 0.133, blue: 0.157, alpha: 1)
                : NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)
        }
    }
}

/// Minute-level recency avoids continuously relaying out every visible row.
struct RelativeClipTime: View {
    var date: Date
    var language: String
    static func label(date: Date, now: Date, language: String) -> String {
        if now.timeIntervalSince(date) < 60 { return Localization.text("刚刚", language: language) }
        let formatter = RelativeDateTimeFormatter(); formatter.locale = Locale(identifier: language)
        formatter.unitsStyle = .short; formatter.dateTimeStyle = .named
        return formatter.localizedString(for: date, relativeTo: now)
    }
    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            Text(Self.label(date: date, now: context.date, language: language))
        }
    }
}

struct GroupManager: View {
    @ObservedObject var model: AppModel
    let scope: GroupScope
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var removing: String?
    @State private var renaming: String?
    @State private var renameText = ""
    @FocusState private var renameFocused: Bool
    @State private var saving = false
    @State private var groupError: String?
    @State private var owner = UUID()
    private var cleanName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var listHeight: CGFloat { min(330, max(200, (NSScreen.main?.visibleFrame.height ?? 800) - 350)) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            PaperSheetHeading(title: "管理分组", symbol: "folder.fill",
                              subtitle: scope == .phrases ? "快捷用语" : "收藏")

            Text(L("拖动分组调整顺序，外侧分组列表同步更新。"))
                .font(.system(size: 11.5))
                .foregroundStyle(PaperPalette.subdued)

            HStack(spacing: 8) {
                TextField(L("新分组名称"), text: $name,
                          prompt: Text(L("新分组名称")).foregroundStyle(PaperPalette.tertiary))
                    .textFieldStyle(.plain)
                    .font(.system(size: 12.5))
                    .padding(.horizontal, 10)
                    .frame(height: 32)
                    .background(PaperPalette.field, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .hairlineBorder(8)
                    .onSubmit { if valid(cleanName) { create() } }

                Button(L("新建分组"), action: create)
                    .buttonStyle(PaperButton(primary: true, height: 32, padding: 14))
                    .disabled(!valid(cleanName))
            }
            .disabled(saving || !model.ready || model.preview)

            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Image(systemName: "tray")
                        .font(.system(size: 12.5))
                        .foregroundStyle(PaperPalette.subdued)
                    Text(L("未分组"))
                        .font(.system(size: 12.5, weight: .medium))
                    Spacer()
                    countBadge("")
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(PaperPalette.capsule.opacity(0.6))

                HairlineDivider()

                ScrollView {
                    VStack(spacing: 6) {
                        ForEach(model.state.groups(scope), id: \.self) { group in
                            GroupManagerRow(model: model, scope: scope, name: group, owner: owner,
                                            canDrag: !saving && renaming == nil) {
                                HStack(spacing: 10) {
                                    Image(systemName: "line.3.horizontal")
                                        .font(.system(size: 12))
                                        .foregroundStyle(PaperPalette.tertiary)
                                    if renaming == group {
                                        TextField(L("分组名称"), text: $renameText)
                                            .textFieldStyle(.plain)
                                            .font(.system(size: 12.5))
                                            .padding(.horizontal, 8)
                                            .frame(height: 28)
                                            .background(PaperPalette.field, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                                            .hairlineBorder(6, color: PaperPalette.accent, width: 1.25)
                                            .focused($renameFocused)
                                            .onAppear { renameFocused = true }
                                            .onSubmit { rename(group) }
                                            .accessibilityLabel(L("分组名称"))
                                        Button(L("保存")) { rename(group) }
                                            .buttonStyle(PaperButton(primary: true, height: 26, padding: 10))
                                            .disabled(!valid(renameText, excluding: group))
                                        Button(L("取消")) { renaming = nil }
                                            .buttonStyle(PaperButton(height: 26, padding: 10))
                                    } else {
                                        Text(group)
                                            .font(.system(size: 12.5, weight: .medium))
                                            .lineLimit(2)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                        countBadge(group)
                                        Button { renaming = group; renameText = group; groupError = nil } label: {
                                            Image(systemName: "pencil")
                                        }
                                        .buttonStyle(ToolbarIconStyle(size: 26))
                                        .help(L("重命名分组"))
                                        .accessibilityLabel(L("重命名分组"))

                                        Button(role: .destructive) { removing = group } label: {
                                            Image(systemName: "trash")
                                                .foregroundStyle(PaperPalette.danger)
                                        }
                                        .buttonStyle(ToolbarIconStyle(size: 26))
                                        .help(L("删除分组"))
                                        .accessibilityLabel(L("删除分组"))
                                    }
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 8)
                                .background(PaperPalette.raised, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                                .hairlineBorder(9)
                            }
                            .disabled(saving)
                        }
                        if model.state.groups(scope).isEmpty {
                            Text(L("还没有分组"))
                                .font(.system(size: 12))
                                .foregroundStyle(PaperPalette.subdued)
                                .padding(32)
                        }
                    }
                    .padding(8)
                }
                .frame(height: listHeight)
            }
            .background(PaperPalette.capsule.opacity(0.4), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
            .hairlineBorder(11)

            if let groupError {
                Text(groupError)
                    .font(.system(size: 11.5))
                    .foregroundStyle(PaperPalette.danger)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack {
                Text(L("删除分组后，内容会移回“未分组”，不会删除任何记录。"))
                    .font(.system(size: 11))
                    .foregroundStyle(PaperPalette.subdued)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 10)
                Button(L("完成")) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                    .buttonStyle(PaperButton(primary: true, height: 30, padding: 16))
                    .disabled(saving)
            }
        }
        .padding(20)
        .frame(width: 520)
        .foregroundStyle(PaperPalette.ink)
        .background(PaperPalette.surface)
        .interactiveDismissDisabled(saving)
        .onDisappear { model.clipDragCoordinator.cancel() }
        .alert(L("删除这个分组？"), isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } })) {
            Button(L("取消"), role: .cancel) { removing = nil }
            Button(L("删除分组"), role: .destructive) {
                if let removing { saving = true; model.deleteGroup(removing, scope: scope, completion: finished) }
                removing = nil
            }
        } message: { Text(L("删除分组后，内容会移回“未分组”，不会删除任何记录。")) }
    }

    private func countBadge(_ group: String) -> some View {
        Text(Localization.itemCount(model.state.groupCount(group, scope: scope), language: model.displayLanguage))
            .font(.system(size: 10.5, weight: .medium))
            .monospacedDigit()
            .foregroundStyle(PaperPalette.subdued)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(PaperPalette.capsule, in: Capsule())
            .fixedSize()
    }

    private func valid(_ text: String, excluding: String? = nil) -> Bool {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines).precomposedStringWithCanonicalMapping
        return !clean.isEmpty && clean.count <= 40 && !model.state.groups(scope).contains {
            $0 != excluding && $0.localizedCaseInsensitiveCompare(clean) == .orderedSame
        }
    }

    private func finished(_ saved: Bool) {
        saving = false
        if !saved { groupError = model.message; model.message = nil }
    }

    private func create() {
        guard valid(cleanName), !saving else { return }
        saving = true; groupError = nil
        model.createGroup(cleanName, scope: scope) { saved in finished(saved); if saved { name = "" } }
    }

    private func rename(_ group: String) {
        guard valid(renameText, excluding: group), !saving else { return }
        saving = true; groupError = nil
        model.renameGroup(group, to: renameText, scope: scope) { saved in finished(saved); if saved { renaming = nil } }
    }
}

private struct GroupManagerRow<Content: View>: View {
    @ObservedObject var model: AppModel
    let scope: GroupScope
    let name: String
    let owner: UUID
    let canDrag: Bool
    @ViewBuilder var content: () -> Content
    @State private var id = UUID()
    var body: some View {
        content().modifier(ClipReordering(model: model, id: id, scope: canDrag ? scope : nil, owner: owner, groupName: name))
    }
}

func title(_ clip: Clip) -> String {
    if !clip.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return clip.title }
    if clip.kind == .file {
        let names = clip.items.flatMap { $0 }.filter { $0.type == NSPasteboard.PasteboardType.fileURL.rawValue }
            .compactMap { String(data: $0.data, encoding: .utf8) }.compactMap(URL.init(string:)).map(\.lastPathComponent)
        return names.isEmpty ? L("文件") : names.joined(separator: ", ")
    }
    return clip.text.isEmpty ? kindTitle(clip.kind) : String(clip.text.prefix(120))
}

func kindTitle(_ kind: ClipKind) -> String {
    let key = switch kind { case .text: "文本"; case .link: "链接"; case .image: "图片"; case .file: "文件" }; return L(key)
}

func symbol(_ kind: ClipKind) -> String {
    switch kind { case .text: "text.alignleft"; case .link: "link"; case .image: "photo"; case .file: "doc" }
}

extension Notification.Name {
    static let copyPanelShown = Notification.Name("copyPanelShown")
    static let copyMainShown = Notification.Name("copyMainShown")
}

struct PhraseEditor: View {
    @ObservedObject var model: AppModel
    var clip: Clip?
    var initialGroup = ""
    @Environment(\.dismiss) var dismiss
    @State private var title = ""
    @State private var text = ""
    @State private var group = ""
    @State private var saving = false
    @State private var saveError: String?
    @FocusState private var focusedField: EditorField?
    private enum EditorField { case title, body }

    func finishedSaving(_ saved: Bool) {
        saving = false
        if saved { dismiss() } else { saveError = model.message; model.message = nil }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            PaperSheetHeading(title: clip == nil ? "新建用语" : "编辑用语", symbol: "text.bubble.fill")

            HStack(spacing: 8) {
                TextField(L("标题（可选）"), text: $title,
                          prompt: Text(L("标题（可选）")).foregroundStyle(PaperPalette.tertiary))
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .padding(.horizontal, 10)
                    .frame(height: 32)
                    .background(PaperPalette.field, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(focusedField == .title ? PaperPalette.accent : PaperPalette.line,
                                          lineWidth: focusedField == .title ? 1.5 : 0.75)
                    }
                    .focused($focusedField, equals: .title)
                    .disabled(saving)

                Picker(L("分组"), selection: $group) {
                    Text(L("未分组")).tag("")
                    ForEach(model.state.phraseGroups, id: \.self) { Text($0).tag($0) }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .controlSize(.small)
                .frame(maxWidth: 140)
                .disabled(saving)
            }

            if let clip, clip.kind == .file || clip.kind == .image {
                Label(clip.kind == .file ? clip.text : L("图片"), systemImage: symbol(clip.kind))
                    .font(.system(size: 12.5))
                    .foregroundStyle(PaperPalette.subdued)
                    .padding(12)
                    .frame(maxWidth: .infinity, minHeight: 140, alignment: .topLeading)
                    .background(PaperPalette.field, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .hairlineBorder(10)
            } else {
                TextEditor(text: $text)
                    .font(.system(size: 13))
                    .scrollContentBackground(.hidden)
                    .padding(10)
                    .frame(minHeight: 180)
                    .background(PaperPalette.field, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(focusedField == .body ? PaperPalette.accent : PaperPalette.line,
                                          lineWidth: focusedField == .body ? 1.5 : 0.75)
                    }
                    .focused($focusedField, equals: .body)
                    .accessibilityLabel(L("用语内容"))
                    .disabled(saving)
            }

            if let saveError {
                Text(saveError)
                    .font(.system(size: 11.5))
                    .foregroundStyle(PaperPalette.danger)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack {
                Spacer()
                Button(L("取消")) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                    .buttonStyle(PaperButton(height: 30, padding: 14))
                    .disabled(saving)
                Button(L(saving ? "正在保存…" : "保存")) {
                    saving = true; saveError = nil
                    if let clip, clip.kind == .file || clip.kind == .image {
                        model.updatePhraseMetadata(clip.id, title: title, group: group, completion: finishedSaving)
                    } else {
                        model.savePhrase(id: clip?.id, title: title, text: text, group: group, completion: finishedSaving)
                    }
                }
                .buttonStyle(PaperButton(primary: true, height: 30, padding: 16))
                .keyboardShortcut("s", modifiers: .command)
                .disabled(saving || !model.ready || ((clip == nil || clip?.kind == .text || clip?.kind == .link) && text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty))
            }
        }
        .padding(20)
        .frame(width: 480)
        .foregroundStyle(PaperPalette.ink)
        .background(PaperPalette.surface)
        .interactiveDismissDisabled(saving)
        .onAppear { title = clip?.title ?? ""; text = clip?.text ?? ""; group = clip?.group ?? initialGroup }
        .onChange(of: model.state.phraseGroups) { _, groups in if !group.isEmpty && !groups.contains(group) { group = "" } }
    }
}

private struct PaperSheetHeading: View {
    let title: String
    let symbol: String
    var subtitle: String? = nil

    var body: some View {
        HStack(spacing: 11) {
            SystemIconTile(symbol: symbol,
                           colors: [Color(red: 0.46, green: 0.31, blue: 0.94), Color(red: 0.34, green: 0.20, blue: 0.80)],
                           size: 36, iconSize: 16, radius: 9)
            VStack(alignment: .leading, spacing: 1.5) {
                Text(L(title))
                    .font(.system(size: 17, weight: .semibold))
                if let subtitle {
                    Text(L(subtitle))
                        .font(.system(size: 11))
                        .foregroundStyle(PaperPalette.subdued)
                }
            }
        }
    }
}

/// A local monitor handles navigation while the search field owns focus.
/// It is scoped to this view's own window and never observes other apps.
struct LibraryKeyboard: NSViewRepresentable {
    var handle: (UInt16) -> Bool
    var copy: () -> Bool
    var copySelection: ((NSAttributedString) -> Void)? = nil
    var selectAll: (() -> Bool)? = nil
    static func performCopy(in window: NSWindow, event: NSEvent) -> Bool {
        guard event.type == .keyDown,
              event.modifierFlags.intersection([.command, .control, .option, .shift]) == .command,
              event.charactersIgnoringModifiers?.lowercased() == "c",
              event.window.map({ $0 === window }) ?? window.isKeyWindow else { return false }
        func find(in view: NSView) -> KeyView? {
            if let keys = view as? KeyView { return keys }
            for child in view.subviews { if let keys = find(in: child) { return keys } }
            return nil
        }
        return window.contentView.flatMap { find(in: $0) }?.handleCopyCommand() ?? false
    }
    final class KeyView: NSView {
        var handle: (UInt16) -> Bool = { _ in false }
        var copy: () -> Bool = { false }
        var copySelection: ((NSAttributedString) -> Void)?
        var selectAll: (() -> Bool)?
        var monitor: Any?
        var trackedMenus: Set<ObjectIdentifier> = []
        var menuObservers: [NSObjectProtocol] = []
        func handleKeyEvent(_ event: NSEvent) -> NSEvent? {
            guard let window, event.window.map({ $0 === window }) ?? window.isKeyWindow,
                  window.attachedSheet == nil, NSApp.modalWindow == nil, trackedMenus.isEmpty else { return event }
            let modifiers = event.modifierFlags.intersection([.command, .control, .option, .shift])
            if modifiers == .command, event.charactersIgnoringModifiers?.lowercased() == "c" {
                return handleCopyCommand() ? nil : event
            }
            if modifiers == .command, event.charactersIgnoringModifiers?.lowercased() == "a",
               (window.firstResponder as? NSTextView)?.isEditable != true, selectAll?() == true { return nil }
            guard modifiers.isEmpty else { return event }
            if let text = window.firstResponder as? NSTextView,
               text.hasMarkedText() || !text.isFieldEditor || [49, 123, 124].contains(event.keyCode) { return event }
            if hasSelectedText(window.firstResponder) { return event }
            return handle(event.keyCode) ? nil : event
        }
        func handleCopyCommand() -> Bool {
            guard let window, window.attachedSheet == nil, NSApp.modalWindow == nil, trackedMenus.isEmpty else { return false }
            if let selection = previewSelection(), let copySelection { copySelection(selection); return true }
            if let text = window.firstResponder as? NSTextView,
               text.hasMarkedText() || text.selectedRanges.contains(where: { $0.rangeValue.length > 0 })
                || (text.isEditable && !text.isFieldEditor) { return false }
            if hasSelectedText(window.firstResponder) { return false }
            return copy()
        }
        func previewSelection() -> NSAttributedString? {
            guard let window, window.attachedSheet == nil, NSApp.modalWindow == nil else { return nil }
            if let editor = window.firstResponder as? NSTextView,
               editor.isEditable || editor.isFieldEditor || editor.hasMarkedText() { return nil }
            if let view = window.firstResponder as? NSView, let selection = selection(in: view) { return selection }
            func findSelection(in view: NSView) -> NSAttributedString? {
                guard !view.isHiddenOrHasHiddenAncestor, !(view is NSTextField) else { return nil }
                if view is NSTextView || view.accessibilityRole() == .staticText,
                   let selected = selection(in: view) { return selected }
                for child in view.subviews { if let selected = findSelection(in: child) { return selected } }
                return nil
            }
            return window.contentView.flatMap { findSelection(in: $0) }
        }
        private func selection(in view: NSView) -> NSAttributedString? {
            guard !(view is NSTextField) else { return nil }
            if let text = view as? NSTextView {
                return PreviewTextView.selectedContent(in: text)
            }
            guard let text = view.accessibilitySelectedText(), !text.isEmpty else { return nil }
            let range = view.accessibilitySelectedTextRange()
            if range.location != NSNotFound, range.length > 0,
               let attributed = view.accessibilityAttributedString(for: range), attributed.string == text {
                return attributed
            }
            return NSAttributedString(string: text)
        }
        private func hasSelectedText(_ responder: NSResponder?) -> Bool {
            guard let view = responder as? NSView else { return false }
            let range = view.accessibilitySelectedTextRange()
            return (range.location != NSNotFound && range.length > 0)
                || (view.accessibilitySelectedTextRanges()?.contains { $0.rangeValue.length > 0 } ?? false)
                || !(view.accessibilitySelectedText()?.isEmpty ?? true)
        }
        func observeMenus() {
            menuObservers = [NotificationCenter.default.addObserver(forName: NSMenu.didBeginTrackingNotification, object: nil, queue: .main) { [weak self] note in
                if let menu = note.object as? NSMenu { self?.trackedMenus.insert(ObjectIdentifier(menu)) }
            }, NotificationCenter.default.addObserver(forName: NSMenu.didEndTrackingNotification, object: nil, queue: .main) { [weak self] note in
                if let menu = note.object as? NSMenu { self?.trackedMenus.remove(ObjectIdentifier(menu)) }
            }]
        }
        func stopObservingMenus() { menuObservers.forEach(NotificationCenter.default.removeObserver); menuObservers = []; trackedMenus = [] }
    }
    func makeNSView(context: Context) -> KeyView {
        let view = KeyView(); view.observeMenus()
        view.monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak view] event in
            guard let view else { return event }
            return view.handleKeyEvent(event)
        }
        return view
    }
    func updateNSView(_ view: KeyView, context: Context) { view.handle = handle; view.copy = copy; view.copySelection = copySelection; view.selectAll = selectAll }
    static func dismantleNSView(_ view: KeyView, coordinator: ()) {
        if let monitor = view.monitor { NSEvent.removeMonitor(monitor) }
        view.stopObservingMenus()
    }
}
