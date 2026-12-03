import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Sends a user-initiated feedback draft to the shared Sparkle endpoint.
public struct SparkleFeedbackClient: Sendable {
    static var resourceBundle: Bundle {
        #if SWIFT_PACKAGE
        return .module
        #else
        return .main
        #endif
    }

    /// Verification labels for the host app's chosen language, including offline states.
    public struct VerificationLanguage: Sendable {
        public let code: String
        private let messages: [String: String]

        private static let catalog: [String: [String: String]] = {
            let bundle = SparkleFeedbackClient.resourceBundle
            var table = [String: [String: String]]()
            for name in ["verify_locales", "feedback_locales"] {
                guard let url = bundle.url(forResource: name, withExtension: "json"),
                      let data = try? Data(contentsOf: url),
                      let strings = try? JSONDecoder().decode([String: [String: String]].self, from: data) else { continue }
                for (code, messages) in strings {
                    table[code, default: [:]].merge(messages) { existing, _ in existing }
                }
            }
            return table
        }()

        private static let english = [
            "email_alternative": "Can’t use the image challenge? Send feedback by email",
            "start": "Start verification",
            "idle_hint": "Each challenge is valid for 5 minutes.",
            "fetching": "Loading challenge",
            "verifying": "Verifying",
            "verified": "Verified",
            "expired": "Expired",
            "expired_body": "This challenge has expired",
            "renew": "Get a new challenge",
            "retry": "Retry",
            "load_title": "Couldn’t load the challenge",
            "check_title": "Couldn’t verify yet",
            "network_hint": "Check your connection and try again.",
            "heading": "Feedback",
            "email": "Contact email",
            "reply": "We’ll reply to this address.",
            "description": "Description",
            "steps": "Include the steps to reproduce the issue, what you expected and what actually happened.",
            "messageHint": "Up to 4,000 characters. Keep passwords and other sensitive details out.",
            "attachments": "Attachments (optional)",
            "add": "Add attachments",
            "remove": "Remove",
            "limits": "Up to 5 files, 10 MiB each and 20 MiB in total.",
            "redact": "Check files for account details, keys and other private information before uploading.",
            "reading": "Reading files…",
            "environment": "Environment details",
            "app_version": "App version",
            "app_build": "Build number",
            "os": "Operating system",
            "architecture": "Processor architecture",
            "localeLabel": "Language",
            "include": "Include the environment details shown above",
            "none": "Not provided",
            "use": "Sparkle uses your email only to reply to this feedback. We use your description and any files or environment details you choose to include to investigate.",
            "cancel": "Cancel",
            "sending": "Sending…",
            "submit": "Send feedback",
            "received": "Feedback received",
            "thanks": "Thank you for taking the time to write. We’ll reply to your email within 48 hours.",
            "receipt": "Feedback ID",
            "copied": "Copied",
            "copy": "Copy feedback ID",
            "done": "Done",
            "retry_submit": "We couldn’t confirm delivery. Your draft and files are still here. Please retry.",
            "bad_product": "Invalid feedback source, service address or product ID.",
            "invalid_file": "Check the file name, format and contents.",
            "invalid_email": "Enter a valid email address.",
            "invalid_message": "Enter a description of 1 to 4,000 characters.",
            "file_size": "Files must be nonempty and no larger than 10 MiB each.",
            "unavailable": "The service is temporarily unavailable. Try again later.",
            "name": "English",
            "title": "Sparkle verification",
            "language": "Verification language",
            "system": "Follow system",
            "get": "Get challenge",
            "refresh": "New challenge",
            "idle": "Get a challenge when you’re ready. It is valid for 5 minutes.",
            "loading": "Loading challenge…",
            "instruction": "From left to right, enter the 6 characters above the solid diamonds. Skip the hollow circles.",
            "placeholder": "Enter 6 characters",
            "alt": "Character challenge with solid diamonds and hollow circles",
            "load_failed": "The challenge could not load. Please try again.",
            "invalid_answer": "Enter the 6 characters from the image.",
            "enter_new": "Enter the new code. Your draft and attachments have been kept.",
            "checking": "Verifying…",
            "verification_expired": "This challenge expired or was replaced. Get a new one.",
            "verification_failed": "Incorrect code. Try again or get a new challenge.",
            "verification_required": "Complete verification for this action before submitting.",
            "verification_busy": "Too many verification requests. Try again later.",
            "verification_offline": "Verification is temporarily unavailable. Try again later.",
            "verification_mode_retired": "Audio verification has been retired. Use the image challenge.",
            "invalid_request": "Invalid verification request.",
            "not_found": "Verification endpoint not found.",
            "api_retired": "This version has been retired. Use the current verification flow.",
        ]

        public init(preferences: [String] = Locale.preferredLanguages) {
            let table = Self.catalog
            let matched = preferences.lazy.compactMap { tag -> String? in
                let parts = tag.lowercased().replacingOccurrences(of: "_", with: "-").split(separator: "-")
                guard let base = parts.first else { return nil }
                let code: String
                switch base {
                case "zh": code = parts.contains(where: { ["hant", "tw", "hk", "mo"].contains($0) }) ? "zh-Hant" : "zh-Hans"
                case "pt": code = "pt-BR"
                default: code = String(base)
                }
                return table[code] != nil ? code : nil
            }.first
            code = matched ?? "en"
            messages = table[code] ?? Self.english
        }

        public subscript(_ key: String) -> String {
            messages[key] ?? Self.english[key] ?? key
        }
    }

    /// Only files explicitly selected by the user. Never collect logs automatically.
    public struct Attachment: Equatable, Sendable {
        public let filename: String
        public let data: Data

        public init(filename: String, data: Data) {
            self.filename = filename
            self.data = data
        }
    }

    public static let productionBaseURL = URL(string: "https://feedback.sparkleai.top")!
    public static let maximumAttachmentCount = 5
    public static let maximumFileBytes = 10 * 1024 * 1024
    public static let maximumTotalBytes = 20 * 1024 * 1024
    public static let fileTypes = [
        "png": "image/png", "jpg": "image/jpeg", "jpeg": "image/jpeg",
        "webp": "image/webp", "gif": "image/gif", "pdf": "application/pdf",
        "txt": "text/plain", "log": "text/plain", "mp4": "video/mp4", "mov": "video/quicktime"
    ]
    public struct Environment: Encodable, Sendable {
        public let os: String?
        public let appVersion: String?
        public let osVersion: String?
        public let appBuild: String?
        public let architecture: String?
        public let language: String?

        public init(
            os: String? = nil,
            appVersion: String? = nil,
            osVersion: String? = nil,
            appBuild: String? = nil,
            architecture: String? = nil,
            language: String? = nil
        ) {
            self.os = os
            self.appVersion = appVersion
            self.osVersion = osVersion
            self.appBuild = appBuild
            self.architecture = architecture
            self.language = language
        }

        /// Create this before showing the environment preview, and send it only if the user opts in.
        public static func current(bundle: Bundle = .main) -> Self {
            #if os(macOS)
            let os = "macOS"
            #elseif os(iOS)
            let os = "iOS / iPadOS"
            #else
            let os: String? = nil
            #endif
            #if arch(arm64)
            let architecture = "arm64"
            #elseif arch(x86_64)
            let architecture = "x86_64"
            #else
            let architecture: String? = nil
            #endif
            let system = ProcessInfo.processInfo.operatingSystemVersion
            return Self(
                os: os,
                appVersion: bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
                osVersion: "\(system.majorVersion).\(system.minorVersion).\(system.patchVersion)",
                appBuild: bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String,
                architecture: architecture,
                language: Locale.preferredLanguages.first
            )
        }

        private enum CodingKeys: String, CodingKey {
            case os, architecture, language
            case osVersion = "os_version"
            case appVersion = "app_version"
            case appBuild = "app_build"
        }
    }

    /// Keep the same draft for retries. Create a new draft after changing its contents.
    public struct Draft: Sendable {
        public let requestID: UUID
        public let email: String
        public let message: String
        public let environment: Environment?
        public let attachments: [Attachment]

        public init(
            email: String,
            message: String,
            environment: Environment? = nil,
            attachments: [Attachment] = [],
            requestID: UUID = UUID()
        ) {
            self.email = email
            self.message = message
            self.environment = environment
            self.attachments = attachments
            self.requestID = requestID
        }
    }

    public struct Receipt: Decodable, Sendable {
        public let id: UUID
        public let createdAt: String

        private enum CodingKeys: String, CodingKey {
            case id
            case createdAt = "created_at"
        }
    }

    public enum Failure: LocalizedError, Sendable {
        case invalidResponse
        case invalidConfiguration
        case invalidCaptcha(String)
        case invalidDraft(String)
        case invalidAttachment(String)
        case rejected(status: Int, code: String?, message: String, field: String? = nil, retryAfter: TimeInterval? = nil)

        public var errorDescription: String? { description(in: VerificationLanguage()) }

        public func description(in language: VerificationLanguage) -> String {
            switch self {
            case .invalidResponse: return language["retry_submit"]
            case .invalidConfiguration: return language["bad_product"]
            case let .invalidCaptcha(message), let .invalidDraft(message): return message
            case let .invalidAttachment(message): return message
            case let .rejected(_, _, message, _, _): return message
            }
        }
    }

    private struct Submission: Encodable {
        let source = "app"
        let product: String
        let requestID: String
        let email: String
        let message: String
        let environment: Environment?

        enum CodingKeys: String, CodingKey {
            case source, product, email, message, environment
            case requestID = "request_id"
        }
    }

    private struct ErrorResponse: Decodable {
        struct Detail: Decodable {
            let field: String?
            let code: String
            let message: String
        }
        let error: Detail
    }

    public enum ChallengeMode: String, Sendable { case image }

    fileprivate actor GrantCache {
        var cached: (request: UUID, ticket: String, expiry: Date)?
        func get(_ id: UUID) -> (ticket: String, expiry: Date)? {
            guard let cached, cached.request == id, cached.expiry > Date() else { return nil }
            return (cached.ticket, cached.expiry)
        }
        func save(_ id: UUID, _ ticket: String, _ expiry: Date) { cached = (id, ticket, expiry) }
    }

    public struct CaptchaChallenge: Sendable, CustomStringConvertible, CustomDebugStringConvertible {
        public let id: String
        public let mode: ChallengeMode
        public let instruction: String
        public let language: String
        public let mediaData: Data
        public var imageData: Data { mediaData }
        public let expiresAt: Date
        fileprivate let cookie: String
        fileprivate let origin: String
        fileprivate let product: String
        fileprivate let grant = GrantCache()
        public var isExpired: Bool { Date() >= expiresAt }
        public var description: String { "Sparkle verification (\(mode.rawValue))" }
        public var debugDescription: String { description }
    }

    private struct ChallengeResponse: Decodable {
        let locale, instruction: String?
        let id, mode, media_url: String
        let expires_in, length: Int
    }
    private struct Grant: Decodable { let ticket: String; let expires_at: Int }

    private final class RedirectGuard: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
        func urlSession(_ session: URLSession, task: URLSessionTask,
                        willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest,
                        completionHandler: @escaping (URLRequest?) -> Void) {
            completionHandler(nil)
        }
    }

    private final class Transport: Sendable {
        let session: URLSession
        init(configuration: URLSessionConfiguration?) {
            let settings = (configuration?.copy() as? URLSessionConfiguration) ?? .ephemeral
            settings.httpCookieStorage = nil
            settings.httpShouldSetCookies = false
            settings.urlCache = nil
            settings.requestCachePolicy = .reloadIgnoringLocalCacheData
            settings.timeoutIntervalForResource = 130
            session = URLSession(configuration: settings, delegate: RedirectGuard(), delegateQueue: nil)
        }
        deinit { session.invalidateAndCancel() }
    }

    private let baseURL: URL
    private let product: String
    public private(set) var verificationLanguage: VerificationLanguage

    mutating func useLanguage(_ code: String) {
        verificationLanguage = VerificationLanguage(preferences: [code])
    }
    private let transport: Transport
    private var origin: String {
        "\(baseURL.scheme?.lowercased() ?? "")://\(baseURL.host?.lowercased() ?? ""):\(baseURL.port ?? (baseURL.scheme == "https" ? 443 : 80))"
    }

    public init(baseURL: URL = productionBaseURL, product: String,
                configuration: URLSessionConfiguration? = nil, language: String? = nil) {
        self.verificationLanguage = VerificationLanguage(preferences: (language.map { [$0] } ?? []) + Locale.preferredLanguages)
        self.baseURL = baseURL
        self.product = product
        self.transport = Transport(configuration: configuration)
    }

    private func validateConfiguration() throws {
        let loopback = ["127.0.0.1", "localhost", "::1"].contains(baseURL.host ?? "")
        guard baseURL.scheme == "https" || (baseURL.scheme == "http" && loopback),
              let host = baseURL.host, !host.isEmpty,
              baseURL.user == nil, baseURL.password == nil,
              baseURL.query == nil, baseURL.fragment == nil,
              baseURL.path.isEmpty || baseURL.path == "/",
              product.range(of: "^[a-z0-9]+(?:-[a-z0-9]+)*$", options: .regularExpression) != nil else {
            throw Failure.invalidConfiguration
        }
    }

    private func endpoint(_ path: String) -> URL { baseURL.appendingPathComponent(path) }
    private static func identifier(_ value: String) -> Bool {
        value.range(of: "^[A-Za-z0-9_-]{32}$", options: .regularExpression) != nil
    }

    @available(macOS 12.0, iOS 15.0, *)
    private func response(_ request: URLRequest, maximumBytes: Int, verification: Bool = false) async throws -> (Data, HTTPURLResponse) {
        var localized = request
        localized.setValue(verificationLanguage.code, forHTTPHeaderField: "Accept-Language")
        let data: Data, result: URLResponse
        do {
            (data, result) = try await transport.session.data(for: localized)
        } catch let error as URLError where verification && error.code != .cancelled {
            throw Failure.rejected(status: 503, code: "verification_offline", message: verificationLanguage["verification_offline"])
        }
        guard let http = result as? HTTPURLResponse, data.count <= maximumBytes else {
            if verification { throw Failure.invalidCaptcha(verificationLanguage["load_failed"]) }
            throw Failure.invalidResponse
        }
        guard http.statusCode == 200 || http.statusCode == 201 else {
            let detail = try? JSONDecoder().decode(ErrorResponse.self, from: data).error
            throw Failure.rejected(status: http.statusCode, code: detail?.code,
                                   message: detail?.message ?? verificationLanguage[verification ? "verification_offline" : "unavailable"],
                                   field: detail?.field,
                                   retryAfter: http.value(forHTTPHeaderField: "Retry-After").flatMap(TimeInterval.init))
        }
        return (data, http)
    }

    @available(macOS 12.0, iOS 15.0, *)
    public func loadCaptcha(replacing previous: CaptchaChallenge? = nil, mode: ChallengeMode = .image) async throws -> CaptchaChallenge {
        try validateConfiguration()
        if let previous, previous.origin != origin || previous.product != product { throw Failure.invalidConfiguration }
        let prefix = "/api/v2/captcha/"
        var parts = URLComponents(url: endpoint("api/v2/captcha/challenges"), resolvingAgainstBaseURL: false)!
        var items = [URLQueryItem(name: "site", value: "feedback"), URLQueryItem(name: "action", value: "app-"+product),
                     URLQueryItem(name: "mode", value: mode.rawValue)]
        if let previous { items.append(URLQueryItem(name: "replace", value: previous.id)) }
        parts.queryItems = items
        var request = URLRequest(url: parts.url!, timeoutInterval: 8)
        request.setValue(previous?.cookie, forHTTPHeaderField: "Cookie")
        let started = Date()
        let (data, http) = try await response(request, maximumBytes: 16384, verification: true)
        guard let c = try? JSONDecoder().decode(ChallengeResponse.self, from: data),
              Self.identifier(c.id), c.length == 6, c.mode == mode.rawValue, (30...300).contains(c.expires_in),
              c.media_url == prefix + c.id + ".png",
              let field = http.value(forHTTPHeaderField: "Set-Cookie"),
              let cookie = HTTPCookie.cookies(withResponseHeaderFields: ["Set-Cookie": field], for: request.url!)
                .first(where: { $0.name == "sparkle_verify_session" && Self.identifier($0.value) }) else { throw Failure.invalidCaptcha(verificationLanguage["load_failed"]) }
        let binding = "\(cookie.name)=\(cookie.value)"
        var mediaRequest = URLRequest(url: endpoint(String(c.media_url.dropFirst())), timeoutInterval: 8)
        mediaRequest.setValue(binding, forHTTPHeaderField: "Cookie")
        let (media, reply) = try await response(mediaRequest, maximumBytes: 131072, verification: true)
        let header = [UInt8](media.prefix(24))
        guard reply.mimeType == "image/png", header.count == 24,
              header.starts(with: [137,80,78,71,13,10,26,10]), String(bytes: header[12..<16], encoding: .ascii) == "IHDR",
              (1...1024).contains(header[16..<20].reduce(0) { ($0 << 8) | UInt32($1) }),
              (1...512).contains(header[20..<24].reduce(0) { ($0 << 8) | UInt32($1) }) else {
            throw Failure.invalidCaptcha(verificationLanguage["load_failed"])
        }
        return CaptchaChallenge(id: c.id, mode: mode, instruction: c.instruction ?? verificationLanguage["instruction"],
                                language: c.locale ?? verificationLanguage.code, mediaData: media, expiresAt: started.addingTimeInterval(TimeInterval(c.expires_in)),
                                cookie: binding, origin: origin, product: product)
    }

    @available(macOS 12.0, iOS 15.0, *)
    public func verify(_ captcha: CaptchaChallenge, answer: String, requestID: UUID) async throws -> Date {
        try await ticket(for: requestID, captcha: captcha, answer: answer).expiry
    }

    @available(macOS 12.0, iOS 15.0, *)
    private func ticket(for requestID: UUID, captcha: CaptchaChallenge, answer: String) async throws -> (ticket: String, expiry: Date) {
        guard captcha.origin == origin, captcha.product == product else { throw Failure.invalidConfiguration }
        if let ticket = await captcha.grant.get(requestID) { return ticket }
        guard !captcha.isExpired else { throw Failure.invalidCaptcha(verificationLanguage["verification_expired"]) }
        let answer = answer.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let pattern = "^[A-Z2-9]{6}$"
        guard answer.range(of: pattern, options: .regularExpression) != nil else { throw Failure.invalidCaptcha(verificationLanguage["invalid_answer"]) }
        var request = URLRequest(url: endpoint("api/v2/captcha/verify"), timeoutInterval: 8)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(captcha.cookie, forHTTPHeaderField: "Cookie")
        request.httpBody = try JSONEncoder().encode(["site":"feedback","action":"app-"+product,"id":captcha.id,
                                                      "answer":answer,"request_id":requestID.uuidString.lowercased()])
        let (data, _) = try await response(request, maximumBytes: 16384, verification: true)
        guard let grant = try? JSONDecoder().decode(Grant.self, from: data) else {
            throw Failure.invalidCaptcha(verificationLanguage["load_failed"])
        }
        let expiry = Date(timeIntervalSince1970: TimeInterval(grant.expires_at))
        guard !grant.ticket.isEmpty, expiry > Date() else { throw Failure.invalidCaptcha(verificationLanguage["verification_expired"]) }
        await captcha.grant.save(requestID, grant.ticket, expiry)
        return (grant.ticket, expiry)
    }

    public enum AttachmentIssue: Error, Sendable {
        case tooManyFiles, fileTooLarge, totalTooLarge, invalidFilename
        case unsupportedType, emptyFile, unreadableFile, invalidContent
    }

    static func contentType(for filename: String) throws -> String {
        guard !filename.isEmpty, filename.unicodeScalars.count <= 180, filename.utf8.count <= 255,
              filename == filename.trimmingCharacters(in: .whitespacesAndNewlines),
              !filename.contains("/"), !filename.contains("\\"),
              !filename.unicodeScalars.contains(where: {
                  switch $0.properties.generalCategory {
                  case .control, .format, .surrogate, .privateUse, .unassigned: return true
                  default: return false
                  }
              }) else { throw AttachmentIssue.invalidFilename }
        guard let type = fileTypes[(filename as NSString).pathExtension.lowercased()] else {
            throw AttachmentIssue.unsupportedType
        }
        return type
    }

    static func validate(_ attachments: [Attachment]) throws {
        guard attachments.count <= maximumAttachmentCount else { throw AttachmentIssue.tooManyFiles }
        var total = 0
        for file in attachments {
            _ = try contentType(for: file.filename)
            guard !file.data.isEmpty else { throw AttachmentIssue.emptyFile }
            guard file.data.count <= maximumFileBytes else { throw AttachmentIssue.fileTooLarge }
            total += file.data.count
            guard total <= maximumTotalBytes else { throw AttachmentIssue.totalTooLarge }
        }
    }

    @available(macOS 12.0, iOS 15.0, *)
    public func submit(_ draft: Draft, captcha: CaptchaChallenge, answer: String) async throws -> Receipt {
        try validateConfiguration()
        try Self.validate(draft.attachments)
        guard !draft.message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, draft.message.count <= 4000,
              draft.email.count <= 254, draft.email.contains("@") else {
            throw Failure.invalidDraft(verificationLanguage["invalid_email"] + " " + verificationLanguage["invalid_message"])
        }
        let payload = Submission(
            product: product,
            requestID: draft.requestID.uuidString.lowercased(),
            email: draft.email,
            message: draft.message,
            environment: draft.environment
        )
        var request = URLRequest(url: endpoint("api/v2/feedback"), timeoutInterval: draft.attachments.isEmpty ? 15 : 120)
        request.httpMethod = "POST"
        request.httpShouldHandleCookies = false
        request.setValue(captcha.cookie, forHTTPHeaderField: "Cookie")
        request.setValue(try await ticket(for: draft.requestID, captcha: captcha, answer: answer).ticket, forHTTPHeaderField: "X-Sparkle-Ticket")
        request.setValue(product, forHTTPHeaderField: "X-Sparkle-Product")
        request.setValue(draft.requestID.uuidString.lowercased(), forHTTPHeaderField: "X-Feedback-Request-ID")
        let metadata = try JSONEncoder().encode(payload)
        if draft.attachments.isEmpty {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = metadata
        } else {
            let boundary = "Sparkle-" + UUID().uuidString
            var body = Data()
            func append(_ text: String) { body.append(contentsOf: text.utf8) }
            append("--\(boundary)\r\nContent-Disposition: form-data; name=\"payload\"\r\nContent-Type: application/json\r\n\r\n")
            body.append(metadata)
            for file in draft.attachments {
                let type = try Self.contentType(for: file.filename)
                let filename = file.filename.replacingOccurrences(of: "\"", with: "\\\"")
                append("\r\n--\(boundary)\r\nContent-Disposition: form-data; name=\"attachments\"; filename=\"\(filename)\"\r\nContent-Type: \(type)\r\n\r\n")
                body.append(file.data)
            }
            append("\r\n--\(boundary)--\r\n")
            request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
            request.httpBody = body
        }

        let (data, _) = try await response(request, maximumBytes: 32768)
        let decoder = JSONDecoder()
        guard let receipt = try? decoder.decode(Receipt.self, from: data) else {
            throw Failure.invalidResponse
        }
        return receipt
    }
}
