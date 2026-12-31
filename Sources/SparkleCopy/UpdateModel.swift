import Combine
import Foundation
import OSLog
import Sparkle

final class UpdateModel: NSObject, ObservableObject, SPUUpdaterDelegate {
    private static let automaticCheckKey = "checkForUpdatesOnLaunch.v1"
    private static let log = Logger(subsystem: "com.sparklecopy.mac", category: "Updates")
    private let defaults: UserDefaults
    @MainActor private lazy var updater = SPUUpdater(hostBundle: .main, applicationBundle: .main,
                                          userDriver: UpdateUserDriver(), delegate: self)
    private var checkAvailability: AnyCancellable?

    @Published var checksOnLaunch: Bool {
        didSet { defaults.set(checksOnLaunch, forKey: Self.automaticCheckKey) }
    }
    @Published private(set) var canCheck = false
    @Published private(set) var startupFailed = false

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        checksOnLaunch = defaults.object(forKey: Self.automaticCheckKey) as? Bool ?? true
    }

    @MainActor func start() {
        guard checkAvailability == nil,
              Bundle.main.object(forInfoDictionaryKey: "SparkleCopyDistribution") as? String == "github" else { return }
        // The app owns launch checks. Sparkle's timer is independent of that policy.
        if updater.automaticallyChecksForUpdates { updater.automaticallyChecksForUpdates = false }
        do {
            try updater.start()
        } catch {
            startupFailed = true
            Self.log.error("Could not start Sparkle updater: \(error.localizedDescription, privacy: .public)")
            return
        }
        startupFailed = false
        checkAvailability = updater.publisher(for: \.canCheckForUpdates)
            .removeDuplicates()
            .sink { [weak self] in self?.canCheck = $0 }

        if checksOnLaunch { updater.checkForUpdatesInBackground() }
    }

    func feedURLString(for updater: SPUUpdater) -> String? {
        // Prefer the channel sealed in this app over Sparkle's legacy defaults override.
        Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") as? String
    }

    @MainActor func checkNow() {
        if canCheck { updater.checkForUpdates() }
    }
}
