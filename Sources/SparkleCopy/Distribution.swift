import AppKit
import SwiftUI

enum Distribution {
    static let releases = URL(string: "https://github.com/Tang1206cc/SparkleCopy/releases/latest")!
    #if SWIFT_PACKAGE
    private static let bundle = Bundle.module
    #else
    private static let bundle = Bundle.main
    #endif

    private static func resource(_ name: String) -> String {
        guard let url = bundle.url(forResource: name, withExtension: nil) else { return "" }
        return (try? String(contentsOf: url, encoding: .utf8)) ?? ""
    }
    static let text = (try? JSONDecoder().decode([String: [String: String]].self,
                                                 from: Data(resource("Distribution.json").utf8))) ?? [:]
    static let licenses = ["NOTICE", "LICENSE", "Sparkle-LICENSE"].map(resource).joined(separator: "\n\n")
    #if SWIFT_PACKAGE
    // CLI previews have no app bundle. Read the checked-in version without enabling updates.
    private static let info = (try? PropertyListSerialization.propertyList(
        from: Data(contentsOf: URL(fileURLWithPath: "Resources/Info.plist")), format: nil
    ) as? [String: Any]) ?? [:]
    #else
    private static let info = Bundle.main.infoDictionary ?? [:]
    #endif
    static let version = info["CFBundleShortVersionString"] as? String ?? "–"
    static let build = info["CFBundleVersion"] as? String ?? "–"
    static func isComplete(_ language: String) -> Bool {
        guard let dictionary = text[language] else { return false }
        return ["版本管理", "检查更新", "启动时检查更新", "更新日志", "SparkleAI 官方仓库",
                "隐私政策", "服务条款", "许可证", "privacy", "terms", "notes"].allSatisfy {
            dictionary[$0]?.isEmpty == false
        } && licenses.contains("Apache License") && licenses.contains("Sparkle")
    }
}

struct UpdatesView: View {
    @ObservedObject var updates: UpdateModel
    var body: some View {
        PaperSettingsLayout(page: .updates, subtitle: "通过 GitHub 获取更新") {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 0) {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 14) {
                            version
                            Spacer(minLength: 12)
                            check
                        }
                        VStack(alignment: .leading, spacing: 12) {
                            version
                            check
                        }
                    }
                    .padding(16)

                    HairlineDivider(subtle: true).padding(.leading, 16)

                    HStack(spacing: 12) {
                        Text(L("启动时检查更新"))
                            .font(.system(size: 12.5))
                            .foregroundStyle(PaperPalette.ink)
                            .accessibilityHidden(true)
                        Spacer(minLength: 6)
                        Toggle(L("启动时检查更新"), isOn: $updates.checksOnLaunch)
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.mini)
                            .accessibilityLabel(L("启动时检查更新"))
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)

                    if updates.startupFailed {
                        HairlineDivider(subtle: true).padding(.leading, 16)
                        HStack(spacing: 6) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.system(size: 11))
                            Text(L("更新服务不可用"))
                                .font(.system(size: 11.5))
                        }
                        .foregroundStyle(PaperPalette.warning)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)
                    }
                }
                .macCard(radius: 10, fill: PaperPalette.raised)

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(L("更新日志"))
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(PaperPalette.subdued)
                            .padding(.leading, 4)
                        Spacer()
                        Link(destination: Distribution.releases) {
                            HStack(spacing: 3.5) {
                                Text("GitHub Releases")
                                Image(systemName: "arrow.up.right")
                                    .font(.system(size: 9.5, weight: .semibold))
                            }
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(PaperPalette.accent)
                        }
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 8) {
                            Text(verbatim: "SparkleCopy \(Distribution.version)")
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundStyle(PaperPalette.ink)
                            Spacer()
                        }
                        HairlineDivider(subtle: true)
                        Text(verbatim: L("notes"))
                            .font(.system(size: 12.5))
                            .foregroundStyle(PaperPalette.ink.opacity(0.86))
                            .lineSpacing(5)
                            .fixedSize(horizontal: false, vertical: true)
                            .textSelection(.enabled)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .macCard(radius: 10, fill: PaperPalette.raised)
                }
            }
        }
    }

    private var version: some View {
        HStack(spacing: 12) {
            Image(nsImage: SparkleTheme.icon)
                .resizable()
                .interpolation(.high)
                .frame(width: 44, height: 44)
                .shadow(color: .black.opacity(0.14), radius: 5, y: 2)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2.5) {
                Text(L("当前版本"))
                    .foregroundStyle(PaperPalette.subdued)
                    .font(.system(size: 11))
                Text(verbatim: "\(Distribution.version) (\(Distribution.build))")
                    .font(.system(size: 17, weight: .semibold, design: .monospaced))
                    .foregroundStyle(PaperPalette.ink)
            }
        }
        .fixedSize()
    }

    private var check: some View {
        Button(action: updates.checkNow) {
            Label(L("检查更新"), systemImage: "arrow.clockwise")
        }
        .buttonStyle(PaperButton(primary: true, height: 29, padding: 13, radius: 7))
        .disabled(!updates.canCheck)
        .fixedSize()
    }
}

@MainActor final class LegalWindow {
    private var window: NSWindow?
    func show(_ model: AppModel) {
        if window == nil {
            let panel = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 670, height: 490),
                                 styleMask: [.titled, .closable, .resizable, .miniaturizable],
                                 backing: .buffered, defer: false)
            panel.title = "SparkleCopy"
            panel.isReleasedWhenClosed = false
            panel.contentMinSize = NSSize(width: 510, height: 320)
            panel.contentViewController = NSHostingController(rootView: LegalView(model: model))
            panel.center()
            window = panel
        }
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}

struct LegalView: View {
    @ObservedObject var model: AppModel
    @State private var selection = 0
    private let titles = ["隐私政策", "服务条款", "许可证"]
    var body: some View {
        let localized = Distribution.text[model.displayLanguage] ?? Distribution.text["en"] ?? [:]
        VStack(spacing: 0) {
            HStack {
                Spacer(minLength: 0)
                Picker("", selection: $selection) {
                    ForEach(titles.indices, id: \.self) { i in
                        Text(localized[titles[i]] ?? titles[i]).tag(i)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(maxWidth: 420)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 9)
            .background(PaperPalette.toolbar)

            HairlineDivider()

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text(localized[titles[selection]] ?? titles[selection])
                        .font(.system(size: 18, weight: .bold))
                        .tracking(-0.3)
                        .foregroundStyle(PaperPalette.ink)
                    HairlineDivider(subtle: true)
                    Text(verbatim: selection == 2 ? Distribution.licenses : localized[selection == 0 ? "privacy" : "terms"] ?? "")
                        .font(selection == 2 ? .system(size: 12, design: .monospaced) : .system(size: 13))
                        .foregroundStyle(PaperPalette.ink.opacity(0.86))
                        .lineSpacing(5.5)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: 620, alignment: .leading)
                .padding(.horizontal, 24)
                .padding(.vertical, 18)
                .frame(maxWidth: .infinity, alignment: .center)
            }
            .id("\(model.displayLanguage)-\(selection)")
            .background(PaperPalette.paperBackground)
        }
        .foregroundStyle(PaperPalette.ink)
        .background(PaperPalette.surface)
        .tint(PaperPalette.accent)
        .onExitCommand { NSApp.keyWindow?.close() }
    }
}
