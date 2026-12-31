import SwiftUI
#if SWIFT_PACKAGE
import CopyCore
#endif
import AppKit
import CoreGraphics

struct SettingsView: View {
    @ObservedObject var model: AppModel
    @State private var confirmClearHistory = false
    private var prefs: Preferences { model.state.preferences }

    func binding<T>(_ path: WritableKeyPath<Preferences, T>) -> Binding<T> {
        Binding(get: { model.state.preferences[keyPath: path] }, set: { value in model.preference { $0[keyPath: path] = value } })
    }

    var body: some View {
        PaperSettingsLayout(
            page: .settings,
            subtitle: "只留下顺手的选择。",
            tileColors: [Color(red: 0.45, green: 0.31, blue: 0.92), Color(red: 0.34, green: 0.20, blue: 0.78)]
        ) {
            VStack(alignment: .leading, spacing: 14) {
                section("通用", symbol: "slider.horizontal.3",
                        tileColors: [Color(red: 0.46, green: 0.48, blue: 0.54), Color(red: 0.33, green: 0.35, blue: 0.40)]) {
                    switchRow("登录时启动", isOn: Binding(get: { model.loginEnabled }, set: model.setLogin))
                    rule
                    VStack(alignment: .leading, spacing: 4) {
                        switchRow("常驻菜单栏", isOn: binding(\.showMenuBar))
                        Text(L("轻驻菜单栏，随时取用。"))
                            .font(.system(size: 11))
                            .foregroundStyle(PaperPalette.subdued)
                    }
                }

                section("记录与保存", symbol: "clipboard.fill",
                        tileColors: [Color(red: 0.16, green: 0.56, blue: 0.96), Color(red: 0.08, green: 0.41, blue: 0.85)]) {
                    switchRow("记录剪贴板", isOn: Binding(get: { model.isRecording }, set: model.setRecording))
                    rule
                    VStack(alignment: .leading, spacing: 4) {
                        switchRow("记录到剪贴内容时播放提示音", isOn: binding(\.recordingSound))
                        Text(L("内容仅保存在这台 Mac，不上传。带有密码或临时标记的内容会自动跳过。"))
                            .font(.system(size: 11))
                            .foregroundStyle(PaperPalette.subdued)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    rule
                    HStack {
                        Text(L("资料库"))
                        Spacer()
                        Text(verbatim: String(format: "%.1f / %d MiB", Double(model.libraryBytes) / 1_048_576, LibraryStore.storageLimit / 1_048_576))
                            .monospacedDigit()
                            .foregroundStyle(model.libraryBytes > LibraryStore.storageLimit * 9 / 10 ? PaperPalette.warning : PaperPalette.subdued)
                    }
                    rule
                    selectRow("历史记录上限", selection: binding(\.maxHistory)) {
                        ForEach([100, 200, 500], id: \.self) { Text("\($0) " + L("条")).tag($0) }
                    }
                    rule
                    VStack(alignment: .leading, spacing: 4) {
                        selectRow("保留时间", selection: binding(\.retentionDays)) {
                            Text(L("7 天")).tag(7); Text(L("30 天")).tag(30); Text(L("90 天")).tag(90); Text(L("不限时间")).tag(0)
                        }
                        Text(L("数量与时间限制在下次记录时生效。收藏和快捷用语会保留。"))
                            .font(.system(size: 11))
                            .foregroundStyle(PaperPalette.subdued)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    rule
                    if #available(macOS 15.4, *) {
                        VStack(alignment: .leading, spacing: 8) {
                            storageLimitNote
                            HStack(alignment: .center, spacing: 12) {
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack(spacing: 6) {
                                        Circle()
                                            .fill(model.clipboardAccess == .allowed ? PaperPalette.positive : PaperPalette.danger)
                                            .frame(width: 6.5, height: 6.5)
                                        Text(L(model.clipboardAccess == .allowed ? "剪贴板访问已允许" : model.clipboardAccess == .denied ? "剪贴板访问已拒绝" : "剪贴板访问待允许"))
                                            .fontWeight(.medium)
                                    }
                                    .font(.system(size: 11))
                                    .foregroundStyle(model.clipboardAccess == .allowed ? PaperPalette.subdued : PaperPalette.ink)
                                    if model.clipboardAccess != .allowed {
                                        Text(L("若系统询问访问剪贴板，请选择允许。持续记录需要在系统设置中允许 SparkleCopy 访问剪贴板。"))
                                            .font(.system(size: 11))
                                            .foregroundStyle(PaperPalette.subdued)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                }
                                Spacer(minLength: 8)
                                clearHistoryButton
                            }
                        }
                    } else {
                        HStack(alignment: .center, spacing: 12) {
                            storageLimitNote
                            Spacer(minLength: 8)
                            clearHistoryButton
                        }
                    }
                }

                section("呼出与使用", symbol: "command",
                        tileColors: [Color(red: 0.45, green: 0.31, blue: 0.92), Color(red: 0.34, green: 0.20, blue: 0.78)]) {
                    VStack(alignment: .leading, spacing: 6) {
                        selectRow("全局呼出快捷键",
                                  selection: Binding(get: { prefs.shortcut }, set: model.setShortcut)) {
                            Text("⇧⌘V").tag("shiftCommandV"); Text("⌥⌘V").tag("optionCommandV"); Text("⌃⌥V").tag("controlOptionV")
                            Text(L("双击 Command")).tag("doubleCommand"); Text(L("双击 Option")).tag("doubleOption")
                            Text(L("关闭")).tag("none")
                        }
                        if model.usesDoubleModifierShortcut {
                            Text(L("连续轻按两次并松开"))
                                .font(.system(size: 11))
                                .foregroundStyle(PaperPalette.subdued)
                        }
                        if model.usesDoubleModifierShortcut && !model.modifierAccess {
                            HStack(spacing: 8) {
                                Button(action: model.requestModifierAccess) {
                                    Label(L("允许输入监控"), systemImage: "checkmark.shield")
                                }
                                .buttonStyle(PaperButton(height: 26, padding: 10))
                                .fixedSize()

                                Label(L("输入监控未允许，双击目前仅在 SparkleCopy 内可用。"),
                                      systemImage: "exclamationmark.triangle")
                                    .font(.system(size: 11))
                                    .foregroundStyle(PaperPalette.warning)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .padding(.top, 2)
                        }
                        if model.shortcutFailed {
                            Label(L(model.usesDoubleModifierShortcut ? "双击呼出尚未就绪，请退出并重新打开 SparkleCopy。" : "快捷键被占用，请选择其他组合。"),
                                  systemImage: "exclamationmark.triangle")
                                .font(.system(size: 11))
                                .foregroundStyle(PaperPalette.warning)
                        }
                    }
                    rule
                    selectRow("面板布局", selection: binding(\.horizontal)) {
                        Text(L("纵向")).tag(false); Text(L("横向")).tag(true)
                    }
                    rule
                    switchRow("默认拷贝为纯文本", isOn: binding(\.plainText))
                    rule
                    switchRow("拷贝后收起面板", isOn: binding(\.closeAfterCopy))
                }

                HStack(spacing: 10) {
                    Button(action: model.exportData) {
                        Label(L("导出数据"), systemImage: "square.and.arrow.up")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PaperButton(height: 36, radius: 10))

                    Button(action: model.importData) {
                        Label(L("导入数据"), systemImage: "square.and.arrow.down")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PaperButton(primary: true, height: 36, radius: 10))
                }
                .disabled(!model.ready || model.preview || model.dataTransferBusy)
            }
            .font(.system(size: 12.5))
            .toggleStyle(.switch)
            .controlSize(.small)
        }
        .alert(L("清空所有剪贴板记录？"), isPresented: $confirmClearHistory) {
            Button(L("取消"), role: .cancel) {}
            Button(L("清空记录"), role: .destructive) { model.clearClipboardHistory() }
        } message: {
            Text(L("此操作仅清空未收藏、未保存为快捷用语的剪贴板记录。已收藏或保存在快捷用语中的内容不受影响。此操作无法撤销。"))
        }
    }

    var storageLimitNote: some View {
        Text(L("单条上限 8 MB，本地资料上限 64 MB。文件仅保存引用，不拷贝原文件。"))
            .font(.system(size: 11))
            .foregroundStyle(PaperPalette.subdued)
            .fixedSize(horizontal: false, vertical: true)
    }

    var clearHistoryButton: some View {
        Button { confirmClearHistory = true } label: {
            Label(L("清空所有剪贴板记录"), systemImage: "trash")
        }
        .buttonStyle(DestructiveButton())
        .disabled(!model.ready)
        .fixedSize()
    }

    private func switchRow(_ title: String, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 10) {
            Text(L(title)).accessibilityHidden(true)
            Spacer(minLength: 4)
            Toggle(L(title), isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.mini)
                .accessibilityLabel(L(title))
        }
        .frame(minHeight: 24)
    }

    private func selectRow<Value: Hashable, Options: View>(
        _ title: String, selection: Binding<Value>, @ViewBuilder options: () -> Options
    ) -> some View {
        HStack(spacing: 10) {
            Text(L(title)).accessibilityHidden(true)
            Spacer(minLength: 4)
            Picker(L(title), selection: selection, content: options)
                .labelsHidden()
                .pickerStyle(.menu)
                .controlSize(.small)
                .fixedSize()
                .accessibilityLabel(L(title))
        }
        .frame(minHeight: 24)
    }

    private var rule: some View { HairlineDivider() }

    func section<Content: View>(
        _ title: String,
        symbol: String,
        tileColors: [Color] = [PaperPalette.accent, PaperPalette.accentStrong],
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                SystemIconTile(symbol: symbol, colors: tileColors, size: 22, iconSize: 11, radius: 5.5)
                Text(L(title))
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(PaperPalette.ink)
            }
            .padding(.bottom, 2)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(PaperPalette.raised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .hairlineBorder(12)
        .shadow(color: .black.opacity(0.04), radius: 5, y: 1.5)
    }
}

struct PaperSettingsLayout<Content: View>: View {
    let page: Page
    let subtitle: String
    var tileColors: [Color] = [Color(red: 0.45, green: 0.31, blue: 0.92), Color(red: 0.34, green: 0.20, blue: 0.78)]
    @ViewBuilder var content: Content

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                SystemIconTile(
                    symbol: page == .about ? "sparkles" : page.symbol,
                    colors: tileColors,
                    size: 42,
                    iconSize: 19,
                    radius: 10
                )
                Text(L(page.rawValue))
                    .font(.system(size: 21, weight: .bold))
                    .tracking(-0.4)
                    .fixedSize(horizontal: false, vertical: true)
                Text(L(subtitle))
                    .font(.system(size: 11.5))
                    .foregroundStyle(PaperPalette.subdued)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.top, 22)
            .frame(width: 184, alignment: .leading)
            .frame(maxHeight: .infinity, alignment: .topLeading)
            .background(SidebarSurface())
            .overlay(alignment: .trailing) { HairlineDivider(vertical: true) }

            ScrollView {
                content
                    .frame(maxWidth: 680, alignment: .leading)
                    .padding(.horizontal, 22)
                    .padding(.vertical, 18)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(PaperPalette.preview)
        }
        .foregroundStyle(PaperPalette.ink)
    }
}

struct LanguageView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        PaperSettingsLayout(
            page: .language,
            subtitle: "选择适合你的界面语言。",
            tileColors: [Color(red: 0.16, green: 0.58, blue: 0.96), Color(red: 0.08, green: 0.42, blue: 0.85)]
        ) {
            VStack(alignment: .leading, spacing: 12) {
                VStack(spacing: 4) {
                    let isSystem = model.state.preferences.language == "system"
                    Button { model.preference { $0.language = "system" } } label: {
                        HStack(spacing: 12) {
                            SystemIconTile(symbol: "desktopcomputer",
                                           colors: [Color(red: 0.45, green: 0.31, blue: 0.92), Color(red: 0.34, green: 0.20, blue: 0.78)],
                                           size: 34, iconSize: 16, radius: 8.5)
                            Text(L("跟随系统"))
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(PaperPalette.ink)
                            Text("macOS")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(PaperPalette.accent)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2.5)
                                .background(PaperPalette.selection, in: Capsule())
                            Spacer()
                            if isSystem {
                                Text(L("当前语言"))
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(PaperPalette.accent)
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.system(size: 15))
                                    .foregroundStyle(PaperPalette.accent)
                            } else {
                                Image(systemName: "circle")
                                    .font(.system(size: 15))
                                    .foregroundStyle(PaperPalette.tertiary)
                            }
                        }
                        .padding(.horizontal, 12)
                        .frame(height: 52)
                        .background(
                            isSystem ? PaperPalette.selection : PaperPalette.capsule.opacity(0.6),
                            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                        )
                        .overlay {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(isSystem ? PaperPalette.selectionBorder : PaperPalette.line, lineWidth: 0.75)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L("跟随系统"))
                    .padding(.bottom, 6)

                    ForEach(Localization.languageChoices, id: \.code) { code, name in
                        let selected = model.state.preferences.language == code
                        Button { model.preference { $0.language = code } } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "character.bubble")
                                    .font(.system(size: 15, weight: .medium))
                                    .foregroundStyle(selected ? PaperPalette.accent : PaperPalette.subdued)
                                    .frame(width: 26)
                                Text(name)
                                    .font(.system(size: 13.5, weight: selected ? .semibold : .regular))
                                    .foregroundStyle(PaperPalette.ink)
                                Spacer()
                                if selected {
                                    Text(L("当前语言"))
                                        .font(.system(size: 11, weight: .medium))
                                        .foregroundStyle(PaperPalette.accent)
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.system(size: 14.5))
                                        .foregroundStyle(PaperPalette.accent)
                                } else {
                                    Image(systemName: "circle")
                                        .font(.system(size: 14.5))
                                        .foregroundStyle(PaperPalette.tertiary)
                                }
                            }
                            .padding(.horizontal, 12)
                            .frame(height: 36)
                        }
                        .buttonStyle(RowStyle(selected: selected, radius: 8))
                        .accessibilityAddTraits(selected ? .isSelected : [])
                        .accessibilityLabel(name)
                    }
                }
                .padding(10)
                .background(PaperPalette.raised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .hairlineBorder(12)
                .shadow(color: .black.opacity(0.04), radius: 5, y: 1.5)

                Text(L("语言切换仅更改界面文字，不会改动你的内容和设置。"))
                    .font(.system(size: 11))
                    .foregroundStyle(PaperPalette.subdued)
                Spacer(minLength: 0)
            }
        }
    }
}

struct AboutView: View {
    private var versionString: String {
        let short = Distribution.version
        let build = Distribution.build
        return "\(short) (\(build))"
    }

    var body: some View {
        PaperSettingsLayout(
            page: .about,
            subtitle: "拷贝之间，自有从容。",
            tileColors: [Color(red: 0.62, green: 0.33, blue: 0.96), Color(red: 0.45, green: 0.22, blue: 0.85)]
        ) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 20) {
                    ZStack {
                        Circle()
                            .fill(
                                RadialGradient(
                                    colors: [PaperPalette.accent.opacity(0.24), PaperPalette.accent.opacity(0.04), .clear],
                                    center: .center, startRadius: 10, endRadius: 74
                                )
                            )
                            .frame(width: 140, height: 140)
                        Image(nsImage: SparkleTheme.icon)
                            .resizable()
                            .frame(width: 96, height: 96)
                            .shadow(color: .black.opacity(0.22), radius: 14, y: 8)
                    }
                    .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 8) {
                        Text("SparkleCopy")
                            .font(.system(size: 28, weight: .bold))
                            .tracking(-0.6)
                        Text(L("拷贝之间，自有从容。"))
                            .font(.system(size: 13))
                            .foregroundStyle(PaperPalette.subdued)
                        HStack(spacing: 8) {
                            Text(versionString)
                                .font(.system(size: 11, weight: .medium, design: .monospaced))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3.5)
                                .background(PaperPalette.capsule, in: Capsule())
                            Text(L("macOS 15 及以上"))
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(PaperPalette.accent)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3.5)
                                .background(PaperPalette.selection, in: Capsule())
                        }
                        .padding(.top, 2)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 20)
                .background(PaperPalette.raised, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .hairlineBorder(14)
                .shadow(color: .black.opacity(0.04), radius: 6, y: 2)

                HStack(spacing: 10) {
                    SystemIconTile(symbol: "chevron.left.forwardslash.chevron.right",
                                   colors: [Color(red: 0.16, green: 0.58, blue: 0.96), Color(red: 0.08, green: 0.42, blue: 0.85)],
                                   size: 26, iconSize: 12, radius: 6)
                    Text(L("SparkleAI 官方仓库"))
                        .foregroundStyle(PaperPalette.subdued)
                    Button { NSWorkspace.shared.open(URL(string: "https://github.com/Tang1206cc/SparkleCopy")!) } label: {
                        Label("Tang1206cc/SparkleCopy", systemImage: "arrow.up.right")
                            .fontWeight(.medium)
                    }
                    .buttonStyle(DocumentLinkStyle())
                    Spacer(minLength: 0)
                }
                .font(.system(size: 12.5))
                .padding(14)
                .background(PaperPalette.raised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .hairlineBorder(12)
                .shadow(color: .black.opacity(0.04), radius: 5, y: 1.5)

                Text("© 2026 Sparkle. All Rights Reserved.")
                    .font(.system(size: 11))
                    .foregroundStyle(PaperPalette.tertiary)
                    .padding(.leading, 4)
            }
        }
    }
}
