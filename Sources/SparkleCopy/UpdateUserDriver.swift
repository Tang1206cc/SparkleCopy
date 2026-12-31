import AppKit
import Combine
import Sparkle
import SwiftUI

/// The native updater owns verification, downloading and installation. The app owns the
/// language and the user's decisions, including when a background check finds an update.
@MainActor
final class UpdateUserDriver: NSObject, SPUUserDriver, ObservableObject, NSWindowDelegate {
    struct Message {
        let key: String
        var arguments: [String] = []
        init(_ key: String, _ arguments: String...) { self.key = key; self.arguments = arguments }
    }
    final class Action {
        let key: String
        let perform: () -> Void
        let repeatable: Bool
        init(_ key: String, repeatable: Bool = false, _ perform: @escaping () -> Void) {
            self.key = key
            self.repeatable = repeatable
            self.perform = perform
        }
    }

    private var heading = Message("")
    private var details: Message?
    private var notes: [String: String] = [:]
    private(set) var actions: [Action] = []
    private var showsProgress = false
    @Published fileprivate var progress: Double?
    private var window: NSWindow?
    private var hosting: NSHostingController<UpdatePanel>?
    private var languageChanges: AnyCancellable?
    private var closeAction: (() -> Void)?
    private var expectedBytes: UInt64 = 0
    private var receivedBytes: UInt64 = 0
    private var installedVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }

    private func show(_ heading: Message, details: Message? = nil, notes: [String: String] = [:],
                      progress: Bool = false, actions: [Action] = [], close: (() -> Void)? = nil,
                      activate: Bool = true) {
        self.heading = heading
        self.details = details
        self.notes = notes
        self.actions = actions
        self.progress = nil
        showsProgress = progress
        closeAction = close
        let firstPresentation = window == nil
        if firstPresentation {
            let panel = NSWindow(contentRect: .zero, styleMask: [.titled, .closable],
                                 backing: .buffered, defer: false)
            panel.isReleasedWhenClosed = false
            panel.title = "SparkleCopy"
            panel.titlebarAppearsTransparent = true
            panel.backgroundColor = .windowBackgroundColor
            panel.delegate = self
            window = panel
            languageChanges = NotificationCenter.default.publisher(for: Localization.changed).sink { [weak self] _ in
                self?.layout(language: Localization.language)
            }
        }
        layout(language: Localization.language, center: firstPresentation)
        window?.standardWindowButton(.closeButton)?.isEnabled = close != nil
        if activate { showUpdateInFocus() } else { window?.orderFront(nil) }
    }

    private func layout(language: String, center: Bool = false) {
        guard let window else { return }
        let screen = (center ? NSApp.keyWindow?.screen : window.screen) ?? NSScreen.main ?? NSScreen.screens.first
        let visible = screen?.visibleFrame.insetBy(dx: 12, dy: 12) ?? NSRect(x: 0, y: 0, width: 800, height: 600)
        let language = Localization.effectiveLanguage(language)
        let strings = UpdateStrings(language)
        let body = notes[language] ?? notes["en"] ?? notes["default"]
        let width = min(visible.width, body == nil && details == nil ? 356 : 456)
        let panel = UpdatePanel(driver: self, title: strings.text(heading),
                                detail: details.map(strings.text), notes: body,
                                notesTitle: Localization.text("更新日志", language: language),
                                actions: actions, strings: strings, showsProgress: showsProgress,
                                width: width, notesLimit: min(128, max(40, visible.height - 290)))
        let host: NSHostingController<UpdatePanel>
        if let hosting {
            host = hosting
            host.rootView = panel
        } else {
            host = NSHostingController(rootView: panel)
            // The window alone owns its frame. A ScrollView's ideal size must never resize it.
            host.sizingOptions = []
            window.contentViewController = host
            hosting = host
        }
        let height = ceil(host.sizeThatFits(in: CGSize(width: width, height: visible.height)).height)
        var frame = window.frameRect(forContentRect: CGRect(x: 0, y: 0, width: width, height: height))
        let old = window.frame
        frame.origin.x = (center ? visible.midX : old.midX) - frame.width / 2
        frame.origin.y = center ? visible.midY - frame.height / 2 : old.maxY - frame.height
        frame.origin.x = max(visible.minX, min(frame.minX, visible.maxX - frame.width))
        frame.origin.y = max(visible.minY, min(frame.minY, visible.maxY - frame.height))
        if window.frame != frame { window.setFrame(frame, display: true) }
    }

    func windowDidChangeScreen(_ notification: Notification) {
        guard hosting != nil else { return }
        layout(language: Localization.language)
    }

    func choose(_ action: Action) {
        // An updater callback may synchronously replace the window with the next stage.
        guard actions.contains(where: { $0 === action }) else { return }
        if !action.repeatable {
            closeAction = nil
            actions = []
        }
        action.perform()
    }
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        guard sender === window, let closeAction else { return false }
        self.closeAction = nil
        actions = []
        closeAction()
        return false
    }
    func showUpdateInFocus() {
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
    func dismissUpdateInstallation() {
        window?.orderOut(nil)
        languageChanges = nil
        hosting = nil
        window?.contentViewController = nil
        window = nil
        actions = []
        closeAction = nil
    }
    func show(_ request: SPUUpdatePermissionRequest, reply: @escaping (SUUpdatePermissionResponse) -> Void) {
        // Launch checks are managed exclusively by the application's own preference.
        reply(.init(automaticUpdateChecks: false, sendSystemProfile: false))
    }
    func showUserInitiatedUpdateCheck(cancellation: @escaping () -> Void) {
        show(Message("Checking for updates…"), progress: true, actions: [Action("Cancel", cancellation)], close: cancellation)
    }

    func showUpdateFound(with item: SUAppcastItem, state: SPUUserUpdateState, reply: @escaping (SPUUserUpdateChoice) -> Void) {
        var localized: [String: String] = [:]
        if let raw = item.propertiesDictionary["sparkleai:localizedNotes"] as? String,
           let map = try? JSONDecoder().decode([String: String].self, from: Data(raw.utf8)) {
            localized = map
        }
        if item.itemDescriptionFormat == "plain-text", let body = item.itemDescription {
            localized["default"] = body
        }
        let dismiss = { reply(.dismiss) }
        let installOnQuit = state.stage == .installing && !item.isInformationOnlyUpdate
        var options = [Action(installOnQuit ? "Install on Quit" : "Remind Me Later", dismiss)]
        if !item.isCriticalUpdate { options.append(Action("Skip This Version") { reply(.skip) }) }
        if item.isInformationOnlyUpdate {
            if let url = item.infoURL, url.scheme == "https" {
                options.append(Action("Learn More…") { NSWorkspace.shared.open(url); dismiss() })
            }
        } else {
            options.append(Action(state.stage == .installing ? "Install and Relaunch" : "Install Update") { reply(.install) })
        }
        let title = item.isCriticalUpdate
            ? Message("An important update to %@ is ready to install", "SparkleCopy")
            : Message("Software Update")
        let sameVersion = installedVersion == item.displayVersionString
        let currentBuild = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String
        let from = sameVersion ? currentBuild.map { "\(installedVersion) (\($0))" } ?? installedVersion : installedVersion
        let to = sameVersion ? "\(item.displayVersionString) (\(item.versionString))" : item.displayVersionString
        show(title, details: Message("SparkleCopy %@  →  %@", from, to),
             notes: localized, actions: options, close: dismiss, activate: state.userInitiated)
    }
    func showUpdateReleaseNotes(with downloadData: SPUDownloadData) {
        if downloadData.mimeType == "text/plain", let text = String(data: downloadData.data, encoding: .utf8) {
            notes["default"] = text
            layout(language: Localization.language)
        }
    }
    func showUpdateReleaseNotesFailedToDownloadWithError(_ error: Error) {
        details = Message("An error occurred in retrieving update information. Please try again later.")
        layout(language: Localization.language)
    }

    func showUpdateNotFoundWithError(_ error: Error, acknowledgement: @escaping () -> Void) {
        let info = (error as NSError).userInfo
        let reason = (info[SPUNoUpdateFoundReasonKey] as? NSNumber).flatMap { SPUNoUpdateFoundReason(rawValue: $0.int32Value) }
        let title: String
        switch reason {
        case .onLatestVersion, .onNewerThanLatestVersion: title = "You’re up to date!"
        case .systemIsTooOld: title = "Your macOS version is too old"
        case .systemIsTooNew: title = "Your macOS version is too new"
        case .hardwareDoesNotSupportARM64: title = "Your Mac is too old"
        default: title = "Unable to Check For Updates"
        }
        show(Message(title), actions: [Action("OK", acknowledgement)], close: acknowledgement)
    }
    func showUpdaterError(_ error: Error, acknowledgement: @escaping () -> Void) {
        let e = error as NSError
        let code = e.domain == SUSparkleErrorDomain ? SUError(rawValue: Int32(clamping: e.code)) : nil
        let message: Message
        switch code {
        case .runningFromDiskImageError, .runningTranslocated:
            message = Message("Use Finder to copy %1$@ to the Applications folder, relaunch it from there, and try again.", "SparkleCopy")
        case .validationError, .signatureError:
            message = Message("The update is improperly signed and could not be validated. Please try again later or contact the app developer.")
        case .downloadError: message = Message("An error occurred while downloading the update. Please try again later.")
        case .unarchivingError: message = Message("An error occurred while extracting the archive. Please try again later.")
        case .installationWriteNoPermissionError:
            message = Message("The installation failed due to not having permission to write the new update.")
        default: message = Message("An error occurred while running the updater. Please try again later.")
        }
        show(Message("Update Error!"), details: message, actions: [Action("OK", acknowledgement)], close: acknowledgement)
    }
    func showDownloadInitiated(cancellation: @escaping () -> Void) {
        expectedBytes = 0
        receivedBytes = 0
        show(Message("Downloading update…"), progress: true, actions: [Action("Cancel", cancellation)], close: cancellation)
    }
    func showDownloadDidReceiveExpectedContentLength(_ expectedContentLength: UInt64) {
        expectedBytes = expectedContentLength
        updateDownloadProgress()
    }
    func showDownloadDidReceiveData(ofLength length: UInt64) {
        receivedBytes += length
        updateDownloadProgress()
    }
    private func updateDownloadProgress() {
        progress = expectedBytes > 0 ? min(1, Double(receivedBytes) / Double(expectedBytes)) : nil
    }
    func showDownloadDidStartExtractingUpdate() { show(Message("Extracting update…"), progress: true) }
    func showExtractionReceivedProgress(_ progress: Double) { self.progress = max(0, min(1, progress)) }
    func showReady(toInstallAndRelaunch reply: @escaping (SPUUserUpdateChoice) -> Void) {
        let later = { reply(.dismiss) }
        let cancel = { reply(.skip) } // At this stage Sparkle cancels this installation only.
        show(Message("Ready to Install"), actions: [
            Action("Cancel", cancel), Action("Install on Quit", later), Action("Install and Relaunch") { reply(.install) }
        ], close: cancel)
    }
    func showInstallingUpdate(withApplicationTerminated terminated: Bool, retryTerminatingApplication: @escaping () -> Void) {
        show(Message("Installing update…"), progress: true,
             actions: terminated ? [] : [Action("Install and Relaunch", repeatable: true, retryTerminatingApplication)])
    }
    func showUpdateInstalledAndRelaunched(_ relaunched: Bool, acknowledgement: @escaping () -> Void) {
        show(Message("Update Installed"), actions: [Action("OK", acknowledgement)], close: acknowledgement)
    }
}

private struct UpdatePanel: View {
    let driver: UpdateUserDriver
    let title: String
    let detail: String?
    let notes: String?
    let notesTitle: String
    let actions: [UpdateUserDriver.Action]
    let strings: UpdateStrings
    let showsProgress: Bool
    let width: CGFloat
    let notesLimit: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 14) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 44, height: 44)
                    .shadow(color: Color.black.opacity(0.16), radius: 4, y: 2)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: title)
                        .font(.system(size: 15.5, weight: .semibold))
                        .foregroundStyle(PaperPalette.ink)
                    if let detail {
                        Text(verbatim: detail)
                            .font(.system(size: 12.5))
                            .foregroundStyle(PaperPalette.subdued)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 14)

            if let notes, !notes.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text(verbatim: notesTitle)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(PaperPalette.accent)
                    ViewThatFits(in: .vertical) {
                        notesText(notes).fixedSize(horizontal: false, vertical: true)
                        ScrollView { notesText(notes) }.frame(height: notesLimit)
                    }
                    .frame(maxHeight: notesLimit, alignment: .topLeading)
                }
                .padding(12)
                .background(PaperPalette.raised, in: RoundedRectangle(cornerRadius: 10)).hairlineBorder(10)
                .padding(.horizontal, 20)
                .padding(.bottom, 14)
            }

            if showsProgress {
                UpdateProgress(driver: driver)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 15)
            }

            if !actions.isEmpty {
                PaperPalette.line.frame(height: 1)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        if let skip { actionButton(skip); Spacer(minLength: 6) }
                        ForEach(otherActions, id: \.key) { actionButton($0) }
                    }
                    VStack(alignment: .trailing, spacing: 6) {
                        ForEach(actions, id: \.key) { actionButton($0) }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.horizontal, 18)
                .padding(.vertical, 11)
                .background(PaperPalette.chrome)
            }
        }
        .frame(width: width)
        .fixedSize(horizontal: false, vertical: true)
        .background(PaperPalette.chrome)
    }

    private func notesText(_ value: String) -> some View {
        Text(verbatim: value)
            .font(.system(size: 12.5))
            .foregroundStyle(PaperPalette.ink)
            .lineSpacing(2.5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .textSelection(.enabled)
    }

    private var skip: UpdateUserDriver.Action? { actions.first { $0.key == "Skip This Version" } }
    private var otherActions: [UpdateUserDriver.Action] { actions.filter { $0.key != "Skip This Version" } }

    private func actionButton(_ action: UpdateUserDriver.Action) -> some View {
        let primary = ["Install Update", "Install and Relaunch", "OK", "Learn More…"].contains(action.key)
        let secondary = action.key == "Skip This Version"
        return Button { driver.choose(action) } label: {
            Text(verbatim: strings.text(.init(action.key)))
                .font(.system(size: 12, weight: primary ? .semibold : .medium))
                .padding(.horizontal, secondary ? 5 : 12)
                .frame(minHeight: 28)
        }
        .buttonStyle(PaperButton(primary: primary, quiet: secondary, height: 30, padding: 2))
        .keyboardShortcut(primary ? .defaultAction : (action.key == actions.first?.key ? .cancelAction : nil))
        .fixedSize()
    }
}

private struct UpdateProgress: View {
    @ObservedObject var driver: UpdateUserDriver
    var body: some View {
        ProgressView(value: driver.progress)
            .progressViewStyle(.linear)
            .tint(PaperPalette.accent)
    }
}

struct UpdateStrings {
    private let bundle: Bundle?
    private let language: String
    init(_ language: String) {
        self.language = language
        let folder = ["en": "Base", "zh-Hans": "zh_CN", "zh-Hant": "zh_TW"][language] ?? language
        bundle = Bundle(for: SPUUpdater.self).resourceURL
            .flatMap { Bundle(url: $0.appendingPathComponent(folder + ".lproj")) }
    }
    func text(_ message: UpdateUserDriver.Message) -> String {
        let fallback = Distribution.text[language]?[message.key] ?? message.key
        let format = bundle?.localizedString(forKey: message.key, value: fallback, table: "Sparkle") ?? fallback
        return String(format: format, arguments: message.arguments)
    }
}
