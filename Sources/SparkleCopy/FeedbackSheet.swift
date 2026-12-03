import SwiftUI
import Combine
import UniformTypeIdentifiers

@MainActor
final class FeedbackForm: ObservableObject {
    enum Delivery {
        case editing, sending, failed(String), sent(SparkleFeedbackClient.Receipt, email: String)
    }

    @Published var email = "" { didSet { draftChanged() } }
    @Published var message = "" { didSet { draftChanged() } }
    @Published var includeEnvironment = false { didSet { draftChanged() } }
    @Published private(set) var attachments: [SparkleFeedbackClient.Attachment] = [] { didSet { draftChanged() } }
    @Published private(set) var delivery: Delivery = .editing
    @Published private(set) var isLoadingAttachments = false
    @Published private(set) var attachmentIssue: SparkleFeedbackClient.AttachmentIssue?
    @Published private(set) var phase: VerifyPhase = .idle
    @Published private(set) var answer = ""
    @Published private(set) var invalidField: String?
    @Published private(set) var retryAt: Date?
    private(set) var captcha: SparkleFeedbackClient.CaptchaChallenge?
    private(set) var displayImage: Image?
    private(set) var detail = "network_hint"
    private(set) var retryAnswer = false
    private var verifiedUntil: Date?
    private var generation = 0
    private var requestID = UUID()
    private var submittedDraft: SparkleFeedbackClient.Draft?
    private var client: SparkleFeedbackClient?
    let environment = SparkleFeedbackClient.Environment.current()

    convenience init() {
        #if SWIFT_PACKAGE
        let endpoint = SparkleFeedbackClient.productionBaseURL.absoluteString
        #else
        let endpoint = Bundle.main.object(forInfoDictionaryKey: "SparkleFeedbackBaseURL") as? String
        #endif
        let configured = endpoint == SparkleFeedbackClient.productionBaseURL.absoluteString
        self.init(client: configured ? SparkleFeedbackClient(product: "sparklecopy") : nil)
    }

    init(client: SparkleFeedbackClient?) { self.client = client }

    var language: SparkleFeedbackClient.VerificationLanguage {
        client?.verificationLanguage ?? .init(preferences: [Localization.effectiveLanguage(Localization.language)])
    }

    func prepare(language: String) {
        client?.useLanguage(language)
        tick(at: Date())
    }

    static let messageLimit = 4_000
    private var cleanEmail: String { email.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var cleanMessage: String {
        message.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var hasValidEmail: Bool {
        let value = cleanEmail
        return value.unicodeScalars.count <= 254 &&
            value.range(of: #"\A[^\s@\x00-\x1F\x7F]+@[^\s@.\x00-\x1F\x7F]+(?:\.[^\s@.\x00-\x1F\x7F]+)+\z"#,
                        options: .regularExpression) != nil
    }

    var messageCount: Int { cleanMessage.unicodeScalars.count }
    var hasValidMessage: Bool {
        (1...Self.messageLimit).contains(messageCount) &&
            cleanMessage.range(of: #"[\x00-\x08\x0B-\x1F\x7F]"#, options: .regularExpression) == nil
    }

    var isSending: Bool {
        if case .sending = delivery { return true }
        return false
    }

    var isBusy: Bool { isSending || isLoadingAttachments }

    var hasUnsentContent: Bool { !email.isEmpty || !message.isEmpty || !attachments.isEmpty }

    var isRateLimited: Bool { retryAt != nil }
    var canReplaceGrant: Bool { submittedDraft != nil }
    var canSend: Bool {
        if case .sent = delivery { return false }
        return client != nil && !isBusy && !isRateLimited && phase == .passed &&
            (verifiedUntil ?? .distantPast) > Date() && hasValidEmail && hasValidMessage
    }

    var sendLabel: FeedbackText { isSending ? .sending : submittedDraft == nil ? .send : .retry }

    var notice: String? {
        if case let .failed(message) = delivery { return message }
        return client == nil ? FeedbackText.unavailable.text : nil
    }

    private func draftChanged() {
        guard !isSending else { return }
        invalidField = nil
        guard let previous = submittedDraft, previous.email != cleanEmail || previous.message != cleanMessage ||
                (previous.environment != nil) != includeEnvironment || previous.attachments != attachments else { return }
        newRequest()
        delivery = .editing
    }

    private func newRequest() {
        submittedDraft = nil
        requestID = UUID()
        resetVerification(to: .idle)
    }

    private func resetVerification(to state: VerifyPhase) {
        generation += 1
        verifiedUntil = nil
        displayImage = nil
        answer = ""
        retryAnswer = false
        phase = state
        // Retain the previous challenge's in-memory session for replacement.
    }

    func tick(at now: Date) {
        if let retryAt, now >= retryAt { self.retryAt = nil }
        guard !isSending, phase.editable || phase == .passed || (phase == .offline && retryAnswer),
              let expiry = verifiedUntil ?? captcha?.expiresAt, expiry <= now else { return }
        resetVerification(to: .expired)
    }

    private func applyRetryDelay(status: Int, seconds: TimeInterval?) {
        guard [429, 503].contains(status), let seconds, seconds.isFinite, seconds > 0 else { return }
        retryAt = Date().addingTimeInterval(seconds)
    }

    func refreshCaptcha() async {
        guard let client, !isBusy, !isRateLimited, phase != .loading, phase != .checking else { return }
        resetVerification(to: .loading)
        let attempt = generation
        do {
            let next = try await client.loadCaptcha(replacing: captcha)
            guard attempt == generation else { return }
            captcha = next
            guard !next.isExpired else { resetVerification(to: .expired); return }
            guard let image = NSImage(data: next.imageData) else { throw SparkleFeedbackClient.Failure.invalidResponse }
            displayImage = Image(nsImage: image)
            phase = .ready
        } catch {
            guard attempt == generation else { return }
            verificationFailed(error, checking: false)
        }
    }

    private func verificationFailed(_ error: Error, checking: Bool) {
        if case let SparkleFeedbackClient.Failure.rejected(status, code, _, _, delay) = error {
            applyRetryDelay(status: status, seconds: delay)
            if code == "verification_failed", checking { phase = .incorrect; return }
            if code == "verification_expired" || code == "verification_required" {
                resetVerification(to: .expired)
                return
            }
            detail = status == 429 ? "verification_busy" : "network_hint"
        } else {
            if checking, captcha?.isExpired == true { resetVerification(to: .expired); return }
            detail = "network_hint"
        }
        retryAnswer = checking
        phase = .offline
    }

    func editAnswer(_ raw: String) {
        guard phase.editable else { return }
        var clean = raw.filter { $0.isASCII && ($0.isLetter || ("2"..."9").contains(String($0))) }.uppercased()
        if phase == .incorrect, clean.count > 6, clean.hasPrefix(answer) { clean.removeFirst(6) }
        answer = String(clean.prefix(6))
        phase = answer.isEmpty ? .ready : .typing
        if answer.count == 6 { Task { await self.checkAnswer() } }
    }

    func checkAnswer() async {
        guard let client, let captcha, !isRateLimited, answer.count == 6,
              phase.editable || (phase == .offline && retryAnswer) else { return }
        guard !captcha.isExpired else { resetVerification(to: .expired); return }
        phase = .checking
        let attempt = generation
        do {
            let expiry = try await client.verify(captcha, answer: answer, requestID: requestID)
            guard generation == attempt else { return }
            verifiedUntil = expiry
            retryAnswer = false
            phase = .passed
        } catch {
            guard generation == attempt else { return }
            verificationFailed(error, checking: true)
        }
    }

    func send() async {
        tick(at: Date())
        guard canSend, let client, let captcha else { return }
        let draft = submittedDraft ?? SparkleFeedbackClient.Draft(
            email: cleanEmail, message: cleanMessage, environment: includeEnvironment ? environment : nil,
            attachments: attachments, requestID: requestID)
        submittedDraft = draft
        invalidField = nil
        delivery = .sending
        do {
            let receipt = try await client.submit(draft, captcha: captcha, answer: answer)
            newRequest()
            self.captcha = nil
            email = ""
            message = ""
            includeEnvironment = false
            attachments = []
            attachmentIssue = nil
            delivery = .sent(receipt, email: draft.email)
        } catch let SparkleFeedbackClient.Failure.rejected(status, code, message, field, delay) {
            applyRetryDelay(status: status, seconds: delay)
            if status == 403, code?.hasPrefix("verification_") == true { resetVerification(to: .expired) }
            if status == 409 { newRequest() }
            invalidField = field
            delivery = .failed(message)
        } catch let issue as SparkleFeedbackClient.AttachmentIssue {
            attachmentIssue = issue
            delivery = .editing
        } catch {
            delivery = .failed(language["retry_submit"])
        }
    }

    func addAttachments(from urls: [URL]) {
        guard !isBusy, !urls.isEmpty else { return }
        guard attachments.count + urls.count <= SparkleFeedbackClient.maximumAttachmentCount else {
            attachmentIssue = .tooManyFiles
            return
        }
        let existing = attachments
        attachmentIssue = nil
        isLoadingAttachments = true
        Task {
            let result = await Task.detached(priority: .userInitiated) {
                do {
                    return Result<[SparkleFeedbackClient.Attachment], Error>.success(
                        try Self.readAttachments(urls, existing: existing)
                    )
                } catch { return .failure(error) }
            }.value
            switch result {
            case let .success(files): attachments = files
            case let .failure(error):
                attachmentIssue = (error as? SparkleFeedbackClient.AttachmentIssue) ?? .unreadableFile
            }
            isLoadingAttachments = false
        }
    }

    nonisolated private static func readAttachments(
        _ urls: [URL], existing: [SparkleFeedbackClient.Attachment]
    ) throws -> [SparkleFeedbackClient.Attachment] {
        var result = existing
        for url in urls {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            _ = try SparkleFeedbackClient.contentType(for: url.lastPathComponent)
            let values = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
            guard values.isRegularFile == true else { throw SparkleFeedbackClient.AttachmentIssue.unreadableFile }
            guard (values.fileSize ?? 0) <= SparkleFeedbackClient.maximumFileBytes else {
                throw SparkleFeedbackClient.AttachmentIssue.fileTooLarge
            }
            let handle = try FileHandle(forReadingFrom: url)
            defer { try? handle.close() }
            var data = Data()
            // Bound the read even if another app grows the file after the size check.
            while data.count <= SparkleFeedbackClient.maximumFileBytes {
                let capacity = min(65_536, SparkleFeedbackClient.maximumFileBytes + 1 - data.count)
                guard let chunk = try handle.read(upToCount: capacity), !chunk.isEmpty else { break }
                data.append(chunk)
            }
            result.append(.init(filename: url.lastPathComponent, data: data))
            try SparkleFeedbackClient.validate(result)
        }
        return result
    }

    func removeAttachment(at index: Int) {
        guard !isBusy, attachments.indices.contains(index) else { return }
        attachments.remove(at: index)
        attachmentIssue = nil
    }

    func attachmentSelectionFailed() {
        attachmentIssue = .unreadableFile
    }

    func didDismiss() {
        if case .sent = delivery { delivery = .editing }
    }

    func copyReceipt(to pasteboard: NSPasteboard = .general) -> Bool {
        guard case let .sent(receipt, _) = delivery else { return false }
        let item = NSPasteboardItem()
        guard item.setString(receipt.id.uuidString.lowercased(), forType: .string),
              item.setString("SparkleCopy", forType: .init("com.sparklecopy.own")) else { return false }
        pasteboard.clearContents()
        return pasteboard.writeObjects([item])
    }
}

// Let AppKit ask the delegate about quitting even when this sheet is open.
private struct FeedbackSheetWindow: NSViewRepresentable {
    final class Host: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            window?.preventsApplicationTerminationWhenModal = false
        }
    }
    func makeNSView(context: Context) -> Host { Host() }
    func updateNSView(_ nsView: Host, context: Context) {}
}

struct FeedbackSheet: View {
    @ObservedObject var form: FeedbackForm
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @FocusState private var focus: Field?
    @State private var selectsAttachments = false
    @State private var copiedReceipt = false

    private enum Field { case email, message }

    var body: some View {
        Group {
            if case let .sent(receipt, email) = form.delivery {
                confirmation(receipt, email: email)
            } else {
                VStack(alignment: .leading, spacing: 16) {
                    ViewThatFits(in: .vertical) {
                        fields.fixedSize(horizontal: false, vertical: true)
                        ScrollView { fields }.scrollBounceBehavior(.basedOnSize)
                    }
                    actions
                }
            }
        }
        .padding(22)
        .frame(width: 532)
        .frame(maxHeight: max(400, (NSApp.keyWindow?.screen ?? NSScreen.main)?.visibleFrame.height ?? 768) - 70)
        .foregroundStyle(PaperPalette.ink)
        .background(PaperPalette.surface)
        .tint(PaperPalette.accent)
        .interactiveDismissDisabled(form.isBusy)
        .background { FeedbackSheetWindow().frame(width: 0, height: 0).accessibilityHidden(true) }
        .onChange(of: form.invalidField) { _, field in
            if field == "email" { focus = .email }
            if field == "message" { focus = .message }
        }
        .onExitCommand {
            if selectsAttachments { selectsAttachments = false }
            else if !form.isBusy { dismiss() }
        }
        .fileImporter(
            isPresented: $selectsAttachments,
            allowedContentTypes: SparkleFeedbackClient.fileTypes.keys.sorted().compactMap { UTType(filenameExtension: $0) },
            allowsMultipleSelection: true
        ) { result in
            switch result {
            case let .success(urls): form.addAttachments(from: urls)
            case let .failure(error):
                if (error as NSError).code != NSUserCancelledError { form.attachmentSelectionFailed() }
            }
        }
    }

    private var fields: some View {
        VStack(alignment: .leading, spacing: 16) {
            heading(L("问题反馈"), subtitle: FeedbackText.intro.text, symbol: "ellipsis.bubble.fill")
            VStack(alignment: .leading, spacing: 14) {
                messageField
                emailField
                attachmentField
                environmentCard
                VerifyCard(form: form)
            }
            .disabled(form.isBusy)
            if let notice = form.notice {
                Label(notice, systemImage: "exclamationmark.circle")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(PaperPalette.danger)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .card(padding: 10)
                    .accessibilityAddTraits(.updatesFrequently)
            }
            if let retryAt = form.retryAt {
                HStack {
                    Image(systemName: "clock")
                    Text(form.language["busy"])
                    Text(timerInterval: Date.distantPast...retryAt, countsDown: true, showsHours: false)
                        .monospacedDigit().fixedSize()
                }.font(.caption)
            }
            Label(form.language["use"] + " " + form.language["hk"], systemImage: "lock.shield")
                .font(.system(size: 11.5))
                .foregroundStyle(PaperPalette.subdued)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var actions: some View {
        VStack(spacing: 14) {
            HairlineDivider()
            HStack(spacing: 8) {
                Spacer()
                Button(L("关闭窗口")) { dismiss() }
                    .buttonStyle(PaperButton(height: 32, padding: 14))
                    .keyboardShortcut(.cancelAction)
                    .disabled(form.isBusy)
                Button {
                    focus = nil
                    Task { await form.send() }
                } label: {
                    HStack(spacing: 6) {
                        if form.isSending {
                            ProgressView().controlSize(.small).accessibilityHidden(true)
                        } else {
                            Image(systemName: "paperplane.fill").accessibilityHidden(true)
                        }
                        Text(form.sendLabel.text)
                    }
                }
                .buttonStyle(PaperButton(primary: true, height: 32, padding: 15))
                .disabled(!form.canSend)
            }
        }
    }


    private var attachmentField: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text(FeedbackText.attachments.text).font(.system(size: 12, weight: .semibold))
                Spacer()
                if form.isLoadingAttachments {
                    ProgressView().controlSize(.small).accessibilityLabel(FeedbackText.readingAttachments.text)
                }
                Button {
                    focus = nil
                    selectsAttachments = true
                } label: {
                    Label(FeedbackText.addAttachments.text, systemImage: "paperclip")
                }
                .buttonStyle(PaperButton(height: 26, padding: 9))
                .disabled(form.attachments.count >= SparkleFeedbackClient.maximumAttachmentCount)
                .help("PNG · JPG · JPEG · WebP · GIF · PDF · TXT · LOG · MP4 · MOV")
            }
            Text(FeedbackText.attachmentLimits.text)
                .font(.system(size: 10.5)).foregroundStyle(PaperPalette.subdued)
            if !form.attachments.isEmpty {
                ScrollView {
                    VStack(spacing: 4) {
                        ForEach(Array(form.attachments.enumerated()), id: \.offset) { index, file in
                            HStack(spacing: 7) {
                                Image(systemName: "doc").foregroundStyle(PaperPalette.accent).accessibilityHidden(true)
                                Text(verbatim: file.filename).lineLimit(1).truncationMode(.middle).help(file.filename)
                                Spacer(minLength: 2)
                                Text(Int64(file.data.count).formatted(.byteCount(style: .file).locale(locale)))
                                    .foregroundStyle(PaperPalette.subdued).fixedSize()
                                Button { form.removeAttachment(at: index) } label: {
                                    Image(systemName: "xmark").font(.system(size: 9, weight: .semibold))
                                }
                                .buttonStyle(PaperButton(quiet: true, height: 22, padding: 4))
                                .accessibilityLabel(FeedbackText.removeAttachment.text + " " + file.filename)
                            }
                            .font(.system(size: 11.5)).padding(.horizontal, 9).padding(.vertical, 4)
                            .background(PaperPalette.raised, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .hairlineBorder(8)
                        }
                    }
                }
                .frame(height: CGFloat(min(form.attachments.count, 3) * 34))
            }
            if let issue = form.attachmentIssue {
                fieldNotice(FeedbackText.attachmentMessage(for: issue))
            }
        }
    }

    private func heading(_ title: String, subtitle: String, symbol: String, success: Bool = false) -> some View {
        HStack(spacing: 14) {
            SystemIconTile(
                symbol: symbol,
                colors: success
                    ? [PaperPalette.positive, PaperPalette.positive.opacity(0.82)]
                    : [Color(red: 0.45, green: 0.31, blue: 0.92), Color(red: 0.34, green: 0.20, blue: 0.78)],
                size: 46, iconSize: 20, radius: 12
            )
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 20, weight: .bold))
                    .tracking(-0.3)
                    .accessibilityAddTraits(.isHeader)
                Text(subtitle)
                    .font(.system(size: 12))
                    .foregroundStyle(PaperPalette.subdued)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
        }
        .padding(14)
        .background(PaperPalette.raised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .hairlineBorder(12)
        .shadow(color: .black.opacity(0.04), radius: 5, y: 1.5)
    }

    private var emailField: some View {
        let title = FeedbackText.email.text
        return VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.system(size: 12, weight: .semibold))
                .accessibilityHidden(true)
            TextField(title, text: $form.email, prompt: Text(verbatim: "name@example.com").foregroundStyle(PaperPalette.tertiary))
                .labelsHidden()
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(PaperPalette.field, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(focus == .email ? PaperPalette.accent : PaperPalette.line,
                                      lineWidth: focus == .email ? 1.5 : 0.75)
                }
                .focused($focus, equals: .email)
                .onSubmit { focus = .message }
                .accessibilityLabel(title)
            if !form.email.isEmpty && !form.hasValidEmail {
                fieldNotice(.invalidEmail)
            }
        }
    }

    private var messageField: some View {
        let count = form.messageCount
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(FeedbackText.message.text).font(.system(size: 12, weight: .semibold))
                    .accessibilityHidden(true)
                Spacer()
                Text("\(count.formatted(.number.locale(locale))) / \(FeedbackForm.messageLimit.formatted(.number.locale(locale)))")
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(count > FeedbackForm.messageLimit ? PaperPalette.danger : PaperPalette.subdued)
            }
            TextEditor(text: $form.message)
                .font(.system(size: 13))
                .scrollContentBackground(.hidden)
                .padding(8)
                .frame(height: 116)
                .background(PaperPalette.field, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(focus == .message ? PaperPalette.accent : PaperPalette.line,
                                      lineWidth: focus == .message ? 1.5 : 0.75)
                }
                .overlay(alignment: .topLeading) {
                    if form.message.isEmpty {
                        Text(FeedbackText.placeholder.text)
                            .font(.system(size: 13))
                            .foregroundStyle(PaperPalette.tertiary)
                            .padding(.horizontal, 13).padding(.vertical, 9)
                            .allowsHitTesting(false).accessibilityHidden(true)
                    }
                }
                .focused($focus, equals: .message)
                .accessibilityLabel(FeedbackText.message.text)
            if !form.message.isEmpty && !form.hasValidMessage {
                fieldNotice(.invalidMessage)
            }
        }
    }

    private func fieldNotice(_ text: FeedbackText) -> some View {
        Text(text.text).font(.system(size: 11)).foregroundStyle(PaperPalette.danger)
    }

    private var environmentCard: some View {
        VStack(alignment: .leading, spacing: 9) {
            DisclosureGroup {
                let info = form.environment
                LabeledContent(form.language["app_version"], value: info.appVersion ?? "—")
                LabeledContent(form.language["app_build"], value: info.appBuild ?? "—")
                LabeledContent(form.language["os"], value: [info.os, info.osVersion].compactMap { $0 }.joined(separator: " "))
                LabeledContent(form.language["architecture"], value: info.architecture ?? "—")
                LabeledContent(form.language["localeLabel"], value: info.language ?? "—")
            } label: {
                Label(form.language["environment"], systemImage: "desktopcomputer")
            }
            .font(.system(size: 12))
            Toggle(form.language["include"], isOn: $form.includeEnvironment)
                .toggleStyle(.checkbox).font(.system(size: 12))
        }
        .foregroundStyle(PaperPalette.subdued)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(padding: 11)
    }

    private func confirmation(_ receipt: SparkleFeedbackClient.Receipt, email: String) -> some View {
        VStack(alignment: .leading, spacing: 15) {
            heading(FeedbackText.received.text, subtitle: form.language["thanks"],
                    symbol: "checkmark.seal.fill", success: true)
            VStack(alignment: .leading, spacing: 6) {
                LabeledContent(form.language["email"], value: email)
                if let time = (try? Date(receipt.createdAt, strategy: .iso8601.year().month().day().time(includingFractionalSeconds: true))) ?? (try? Date(receipt.createdAt, strategy: .iso8601)) {
                    LabeledContent(form.language["received_at"]) { Text(time, format: .dateTime.year().month().day().hour().minute().second()) }
                } else {
                    LabeledContent(form.language["received_at"], value: receipt.createdAt)
                }
                Text(FeedbackText.receipt.text).font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(PaperPalette.subdued)
                Text(receipt.id.uuidString.lowercased())
                    .font(.system(size: 13, weight: .medium, design: .monospaced))
                    .textSelection(.enabled)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card(padding: 13)
            HStack {
                Button(copiedReceipt ? form.language["copied"] : form.language["copy"]) {
                    copiedReceipt = form.copyReceipt()
                }
                .buttonStyle(PaperButton(height: 32, padding: 13))
                Spacer()
                Button(L("好")) { dismiss() }
                    .buttonStyle(PaperButton(primary: true, height: 32, padding: 18))
                    .keyboardShortcut(.defaultAction)
            }
        }
    }
}
