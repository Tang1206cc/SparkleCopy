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

    private var storageRatio: Double {
        guard LibraryStore.storageLimit > 0 else { return 0 }
        return min(1, max(0, Double(model.libraryBytes) / Double(LibraryStore.storageLimit)))
    }

    private var storageHigh: Bool {
        model.libraryBytes > LibraryStore.storageLimit * 9 / 10
    }

    var body: some View {
        PaperSettingsLayout(page: .settings, subtitle: "只留下顺手的选择。") {
            VStack(alignment: .leading, spacing: 14) {
                groupedSection("通用") {
                    switchRow("登录时启动", isOn: Binding(get: { model.loginEnabled }, set: model.setLogin))
                    insetRule
                    switchRow("常驻菜单栏", subtitle: "轻驻菜单栏，随时取用。", isOn: binding(\.showMenuBar))
                }

                groupedSection("记录与保存") {
                    switchRow("记录剪贴板", isOn: Binding(get: { model.isRecording }, set: model.setRecording))
                    insetRule
                    switchRow("记录到剪贴内容时播放提示音",
                              subtitle: "内容仅保存在这台 Mac，不上传。带有密码或临时标记的内容会自动跳过。",
                              isOn: binding(\.recordingSound))
                    insetRule
                    VStack(alignment: .leading, spacing: 7) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(L("资料库"))
                                .font(.system(size: 12.5))
                                .foregroundStyle(PaperPalette.ink)
                            Spacer()
                            Text(verbatim: String(format: "%.1f / %d MiB", Double(model.libraryBytes) / 1_048_576, LibraryStore.storageLimit / 1_048_576))
                                .font(.system(size: 11.5, weight: .medium))
                                .monospacedDigit()
                                .foregroundStyle(storageHigh ? PaperPalette.warning : PaperPalette.subdued)
                        }
                        GeometryReader { proxy in
                            ZStack(alignment: .leading) {
                                Capsule()
                                    .fill(PaperPalette.capsule)
                                if storageRatio > 0 {
                                    Capsule()
                                        .fill(storageHigh ? PaperPalette.warning : PaperPalette.accent)
                                        .frame(width: max(4, proxy.size.width * storageRatio))
                                }
                            }
                        }
                        .frame(height: 4)
                        .accessibilityHidden(true)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)

                    insetRule
                    selectRow("历史记录上限", selection: binding(\.maxHistory)) {
                        ForEach([100, 200, 500], id: \.self) { Text("\($0) " + L("条")).tag($0) }
                    }
                    insetRule
                    selectRow("保留时间",
                              subtitle: "数量与时间限制在下次记录时生效。收藏和快捷用语会保留。",
                              selection: binding(\.retentionDays)) {
                        Text(L("7 天")).tag(7); Text(L("30 天")).tag(30); Text(L("90 天")).tag(90); Text(L("不限时间")).tag(0)
                    }
                    insetRule
                    if #available(macOS 15.4, *) {
                        VStack(alignment: .leading, spacing: 9) {
                            storageLimitNote
                            HStack(alignment: .center, spacing: 12) {
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 6) {
                                        Circle()
                                            .fill(model.clipboardAccess == .allowed ? PaperPalette.positive : PaperPalette.danger)
                                            .frame(width: 6, height: 6)
                                        Text(L(model.clipboardAccess == .allowed ? "剪贴板访问已允许" : model.clipboardAccess == .denied ? "剪贴板访问已拒绝" : "剪贴板访问待允许"))
                                            .fontWeight(.medium)
                                    }
                                    .font(.system(size: 11.5))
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
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                    } else {
                        HStack(alignment: .center, spacing: 12) {
                            storageLimitNote
                            Spacer(minLength: 8)
                            clearHistoryButton
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                    }
                }

                groupedSection("呼出与使用") {
                    VStack(alignment: .leading, spacing: 7) {
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(L("全局呼出快捷键"))
                                    .font(.system(size: 12.5))
                                    .foregroundStyle(PaperPalette.ink)
                                    .accessibilityHidden(true)
                                if model.usesDoubleModifierShortcut {
                                    Text(L("连续轻按两次并松开"))
                                        .font(.system(size: 11))
                                        .foregroundStyle(PaperPalette.subdued)
                                }
                            }
                            Spacer(minLength: 6)
                            Picker(L("全局呼出快捷键"),
                                   selection: Binding(get: { prefs.shortcut }, set: model.setShortcut)) {
                                Text("⇧⌘V").tag("shiftCommandV"); Text("⌥⌘V").tag("optionCommandV"); Text("⌃⌥V").tag("controlOptionV")
                                Text(L("双击 Command")).tag("doubleCommand"); Text(L("双击 Option")).tag("doubleOption")
                                Text(L("关闭")).tag("none")
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                            .controlSize(.small)
                            .fixedSize()
                            .accessibilityLabel(L("全局呼出快捷键"))
                        }

                        if model.usesDoubleModifierShortcut && !model.modifierAccess {
                            HStack(spacing: 9) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(PaperPalette.warning)
                                Text(L("输入监控未允许，双击目前仅在 SparkleCopy 内可用。"))
                                    .font(.system(size: 11))
                                    .foregroundStyle(PaperPalette.ink.opacity(0.84))
                                    .fixedSize(horizontal: false, vertical: true)
                                Spacer(minLength: 6)
                                Button(action: model.requestModifierAccess) {
                                    Text(L("允许输入监控"))
                                }
                                .buttonStyle(PaperButton(height: 24, padding: 9, radius: 6))
                                .fixedSize()
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(PaperPalette.warningFill, in: RoundedRectangle(cornerRadius: 7.5, style: .continuous))
                            .hairlineBorder(7.5, color: PaperPalette.warning.opacity(0.22))
                        }

                        if model.shortcutFailed {
                            HStack(spacing: 6) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .font(.system(size: 11))
                                Text(L(model.usesDoubleModifierShortcut ? "双击呼出尚未就绪，请退出并重新打开 SparkleCopy。" : "快捷键被占用，请选择其他组合。"))
                                    .font(.system(size: 11))
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .foregroundStyle(PaperPalette.warning)
                            .padding(.top, 2)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)

                    insetRule
                    selectRow("面板布局", selection: binding(\.horizontal)) {
                        Text(L("纵向")).tag(false); Text(L("横向")).tag(true)
                    }
                    insetRule
                    switchRow("默认拷贝为纯文本", isOn: binding(\.plainText))
                    insetRule
                    switchRow("拷贝后收起面板", isOn: binding(\.closeAfterCopy))
                }

                HStack(spacing: 10) {
                    Button(action: model.exportData) {
                        Label(L("导出数据"), systemImage: "square.and.arrow.up")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PaperButton(height: 32, radius: 8))

                    Button(action: model.importData) {
                        Label(L("导入数据"), systemImage: "square.and.arrow.down")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PaperButton(primary: true, height: 32, radius: 8))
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
        .buttonStyle(DestructiveButton(height: 26))
        .disabled(!model.ready)
        .fixedSize()
    }

    private func switchRow(_ title: String, subtitle: String? = nil, isOn: Binding<Bool>) -> some View {
        HStack(alignment: subtitle == nil ? .center : .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 2.5) {
                Text(L(title))
                    .font(.system(size: 12.5))
                    .foregroundStyle(PaperPalette.ink)
                    .accessibilityHidden(true)
                if let subtitle {
                    Text(L(subtitle))
                        .font(.system(size: 11))
                        .foregroundStyle(PaperPalette.subdued)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 6)
            Toggle(L(title), isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.mini)
                .accessibilityLabel(L(title))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8.5)
    }

    private func selectRow<Value: Hashable, Options: View>(
        _ title: String, subtitle: String? = nil, selection: Binding<Value>, @ViewBuilder options: () -> Options
    ) -> some View {
        HStack(alignment: subtitle == nil ? .center : .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 2.5) {
                Text(L(title))
                    .font(.system(size: 12.5))
                    .foregroundStyle(PaperPalette.ink)
                    .accessibilityHidden(true)
                if let subtitle {
                    Text(L(subtitle))
                        .font(.system(size: 11))
                        .foregroundStyle(PaperPalette.subdued)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 6)
            Picker(L(title), selection: selection, content: options)
                .labelsHidden()
                .pickerStyle(.menu)
                .controlSize(.small)
                .fixedSize()
                .accessibilityLabel(L(title))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8.5)
    }

    private var insetRule: some View {
        HairlineDivider(subtle: true).padding(.leading, 14)
    }

    private func groupedSection<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(L(title))
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(PaperPalette.subdued)
                .padding(.leading, 4)

            VStack(alignment: .leading, spacing: 0) {
                content()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .macCard(radius: 10, fill: PaperPalette.raised)
        }
    }
}

struct LanguageView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        PaperSettingsLayout(page: .language, subtitle: "选择适合你的界面语言。") {
            VStack(alignment: .leading, spacing: 14) {
                let isSystem = model.state.preferences.language == "system"
                Button { model.preference { $0.language = "system" } } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "desktopcomputer")
                            .font(.system(size: 13.5, weight: .medium))
                            .foregroundStyle(isSystem ? PaperPalette.accent : PaperPalette.subdued)
                            .frame(width: 24, height: 24)
                            .background(isSystem ? PaperPalette.selection : PaperPalette.capsule,
                                        in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                        Text(L("跟随系统"))
                            .font(.system(size: 13, weight: isSystem ? .semibold : .medium))
                            .foregroundStyle(PaperPalette.ink)
                        Text("macOS")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(PaperPalette.subdued)
                            .padding(.horizontal, 6.5)
                            .padding(.vertical, 2)
                            .background(PaperPalette.capsule, in: Capsule())
                        Spacer()
                        if isSystem {
                            Text(L("当前语言"))
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(PaperPalette.accent)
                            Image(systemName: "checkmark")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(PaperPalette.accent)
                        }
                    }
                    .padding(.horizontal, 14)
                    .frame(height: 40)
                    .contentShape(Rectangle())
                }
                .buttonStyle(RowStyle(selected: isSystem, radius: 10))
                .macCard(radius: 10, fill: PaperPalette.raised)
                .accessibilityLabel(L("跟随系统"))
                .accessibilityAddTraits(isSystem ? .isSelected : [])

                VStack(spacing: 0) {
                    let choices = Localization.languageChoices
                    ForEach(Array(choices.enumerated()), id: \.element.code) { index, choice in
                        let selected = model.state.preferences.language == choice.code
                        Button { model.preference { $0.language = choice.code } } label: {
                            HStack(spacing: 10) {
                                Text(choice.name)
                                    .font(.system(size: 13, weight: selected ? .semibold : .regular))
                                    .foregroundStyle(PaperPalette.ink)
                                Spacer()
                                if selected {
                                    Text(L("当前语言"))
                                        .font(.system(size: 11, weight: .medium))
                                        .foregroundStyle(PaperPalette.accent)
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(PaperPalette.accent)
                                }
                            }
                            .padding(.horizontal, 14)
                            .frame(height: 34)
                        }
                        .buttonStyle(RowStyle(selected: selected, radius: 0))
                        .accessibilityAddTraits(selected ? .isSelected : [])
                        .accessibilityLabel(choice.name)

                        if index + 1 < choices.count {
                            HairlineDivider(subtle: true).padding(.leading, 14)
                        }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .macCard(radius: 10, fill: PaperPalette.raised)

                Text(L("语言切换仅更改界面文字，不会改动你的内容和设置。"))
                    .font(.system(size: 11))
                    .foregroundStyle(PaperPalette.subdued)
                    .padding(.leading, 4)
            }
        }
    }
}

struct AboutView: View {
    private var versionString: String {
        "\(Distribution.version) (\(Distribution.build))"
    }

    var body: some View {
        PaperSettingsLayout(page: .about, subtitle: "拷贝之间，自有从容。") {
            VStack(alignment: .leading, spacing: 14) {
                VStack(spacing: 14) {
                    Image(nsImage: SparkleTheme.icon)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: 84, height: 84)
                        .shadow(color: .black.opacity(0.18), radius: 12, y: 6)
                        .accessibilityHidden(true)

                    VStack(spacing: 5) {
                        Text("SparkleCopy")
                            .font(.system(size: 24, weight: .bold))
                            .tracking(-0.5)
                            .foregroundStyle(PaperPalette.ink)
                        Text(L("拷贝之间，自有从容。"))
                            .font(.system(size: 12.5))
                            .foregroundStyle(PaperPalette.subdued)
                    }

                    HStack(spacing: 7) {
                        Text(versionString)
                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                            .foregroundStyle(PaperPalette.ink.opacity(0.82))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 3.5)
                            .background(PaperPalette.capsule, in: Capsule())
                        Text(L("macOS 15 及以上"))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(PaperPalette.accent)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 3.5)
                            .background(PaperPalette.selection, in: Capsule())
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 20)
                .padding(.horizontal, 20)
                .macCard(radius: 12, fill: PaperPalette.raised)

                HStack(spacing: 10) {
                    Image(systemName: "chevron.left.forwardslash.chevron.right")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(PaperPalette.subdued)
                        .frame(width: 24, height: 24)
                        .background(PaperPalette.capsule, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    Text(L("SparkleAI 官方仓库"))
                        .font(.system(size: 12.5))
                        .foregroundStyle(PaperPalette.ink)
                    Spacer(minLength: 8)
                    Button { NSWorkspace.shared.open(URL(string: "https://github.com/Tang1206cc/SparkleCopy")!) } label: {
                        HStack(spacing: 4) {
                            Text("Tang1206cc/SparkleCopy")
                            Image(systemName: "arrow.up.right")
                                .font(.system(size: 10, weight: .semibold))
                        }
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(PaperPalette.accent)
                    }
                    .buttonStyle(DocumentLinkStyle())
                }
                .padding(.horizontal, 14)
                .frame(height: 44)
                .macCard(radius: 10, fill: PaperPalette.raised)

                Text("© 2026 Sparkle. All Rights Reserved.")
                    .font(.system(size: 11))
                    .foregroundStyle(PaperPalette.tertiary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.top, 4)
            }
        }
    }
}
