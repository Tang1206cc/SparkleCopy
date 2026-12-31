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
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 14) {
                    ViewThatFits(in: .horizontal) {
                        HStack { version; Spacer(minLength: 16); check }
                        VStack(alignment: .leading, spacing: 12) { version; check }
                    }
                    HairlineDivider()
                    Toggle(isOn: $updates.checksOnLaunch) {
                        Label(L("启动时检查更新"), systemImage: "arrow.clockwise")
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    if updates.startupFailed {
                        Text(L("更新服务不可用")).foregroundStyle(PaperPalette.warning)
                    }
                }
                .padding(18)
                .background(PaperPalette.raised, in: RoundedRectangle(cornerRadius: 14))
                .hairlineBorder(14)

                HStack {
                    Text(L("更新日志")).font(.headline)
                    Spacer()
                    Link(destination: Distribution.releases) {
                        Label("GitHub Releases", systemImage: "arrow.up.right")
                    }.font(.callout)
                }
                VStack(alignment: .leading, spacing: 12) {
                    Text(verbatim: "SparkleCopy \(Distribution.version)").fontWeight(.semibold)
                    Text(verbatim: L("notes"))
                        .lineSpacing(5).fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(18)
                .background(PaperPalette.raised, in: RoundedRectangle(cornerRadius: 14))
                .hairlineBorder(14)
            }
        }
    }

    private var version: some View {
        HStack(spacing: 12) {
            Image(nsImage: SparkleTheme.icon).resizable().frame(width: 48, height: 48)
            VStack(alignment: .leading, spacing: 3) {
                Text(L("当前版本")).foregroundStyle(PaperPalette.subdued).font(.callout)
                Text(verbatim: "\(Distribution.version) (\(Distribution.build))")
                    .font(.system(size: 19, weight: .semibold, design: .monospaced))
            }
        }.fixedSize()
    }

    private var check: some View {
        Button(action: updates.checkNow) {
            Label(L("检查更新"), systemImage: "arrow.clockwise.circle")
        }.buttonStyle(PaperButton(primary: true, height: 32, padding: 13))
            .disabled(!updates.canCheck).fixedSize()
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
            Picker("", selection: $selection) {
                ForEach(titles.indices, id: \.self) { i in
                    Text(localized[titles[i]] ?? titles[i]).tag(i)
                }
            }.labelsHidden().pickerStyle(.segmented).padding(16)
            HairlineDivider()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(localized[titles[selection]] ?? titles[selection]).font(.title2.bold())
                    Text(verbatim: selection == 2 ? Distribution.licenses : localized[selection == 0 ? "privacy" : "terms"] ?? "")
                        .font(.system(size: 14)).lineSpacing(5)
                        .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                }
                .padding(24).frame(maxWidth: .infinity, alignment: .leading)
            }.id("\(model.displayLanguage)-\(selection)").background(PaperPalette.canvas)
        }
        .foregroundStyle(PaperPalette.ink).background(PaperPalette.surface)
        .tint(PaperPalette.accent)
        .onExitCommand { NSApp.keyWindow?.close() }
    }
}
