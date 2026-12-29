import ExpenseCore
import Foundation

/// Typed access to the few settings stored in `UserDefaults`.
///
/// All keys are namespaced. There is deliberately no default `UserDefaults`: every caller passes
/// its preferences, so a test cannot reach the app's real domain by forgetting an argument.
/// Only `AppSession.live()` uses `AppPreferences.live`; tests use isolated suites.
struct AppPreferences: @unchecked Sendable {
    private enum Key {
        static let onboardingStep = "tapspend.onboarding.completedStep"
        static let defaultCurrency = "tapspend.defaultCurrency"
        static let appLockEnabled = "tapspend.appLock.enabled"
        static let lastAutomatedCapture = "tapspend.lastAutomatedCapture"
        static let lastCaptureWasEmpty = "tapspend.lastAutomatedCapture.wasEmpty"
        static let categorySeedVersion = "tapspend.categorySeedVersion"
        static let lastBackupAt = "tapspend.backup.lastSavedAt"
    }

    /// EUR until the user picks another currency (requirement 17.1).
    static let fallbackCurrencyCode = "EUR"

    /// The app's real preferences (the standard domain).
    static let live = AppPreferences(defaults: .standard)

    /// Posted after every `recordAutomatedCapture`, from whichever thread wrote it. Screens that show the
    /// automation state (Home) re-read `automationSetup` when it arrives, so a capture made through the
    /// App Intent while they are on screen is reflected without a relaunch.
    static let automationSetupDidChange = Notification.Name("tapspend.automationSetupDidChange")
    /// Serializes the time and flag pair, so a reader never sees one from a different capture.
    private static let captureRecordLock = NSLock()
    private let defaults: UserDefaults

    init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    /// Number of onboarding steps completed so far; 0 means onboarding has not started.
    var completedOnboardingSteps: Int {
        get { defaults.integer(forKey: Key.onboardingStep) }
        nonmutating set { defaults.set(max(0, newValue), forKey: Key.onboardingStep) }
    }

    var defaultCurrencyCode: String {
        get { defaults.string(forKey: Key.defaultCurrency) ?? Self.fallbackCurrencyCode }
        nonmutating set { defaults.set(newValue, forKey: Key.defaultCurrency) }
    }

    /// The currency for captures without an indicator and for new manual expenses. A stored code
    /// that is not valid falls back to EUR. Changing it never touches expenses already stored
    /// (requirements 17.2 and 17.3): each keeps the currency it was saved with.
    var defaultCurrency: CurrencyCode {
        get { CurrencyCode(defaultCurrencyCode) ?? .eur }
        nonmutating set { defaultCurrencyCode = newValue.rawValue }
    }
    /// Disabled until the user turns it on (requirement 15.1).
    var isAppLockEnabled: Bool {
        get { defaults.bool(forKey: Key.appLockEnabled) }
        nonmutating set { defaults.set(newValue, forKey: Key.appLockEnabled) }
    }

    /// When the user last saved a Backup_File, or nil if never (requirement 36.16). Kept by Reset and restore.
    var lastBackupAt: Date? {
        get { defaults.object(forKey: Key.lastBackupAt) as? Date }
        nonmutating set { defaults.set(newValue, forKey: Key.lastBackupAt) }
    }
    /// Time of the most recent automated capture, or nil if none has happened yet.
    var lastAutomatedCapture: Date? {
        get { defaults.object(forKey: Key.lastAutomatedCapture) as? Date }
        nonmutating set { defaults.set(newValue, forKey: Key.lastAutomatedCapture) }
    }

    /// Records an automated capture: its time and whether it was an Empty_Capture, written together
    /// so they always describe the same capture (requirement 23.2). A later capture overwrites both.
    func recordAutomatedCapture(at date: Date, completeness: CaptureCompleteness) {
        Self.captureRecordLock.withLock {
            defaults.set(date, forKey: Key.lastAutomatedCapture)
            defaults.set(completeness == .empty, forKey: Key.lastCaptureWasEmpty)
        }
        // Outside the lock, so an observer that reads `automationSetup` straight away is not blocked.
        NotificationCenter.default.post(name: Self.automationSetupDidChange, object: nil)
    }

    /// What the automation guide, the Home reminder and Settings need to know about the automation.
    var automationSetup: AutomationSetupState {
        Self.captureRecordLock.withLock {
            AutomationSetupState(
                lastCapture: lastAutomatedCapture,
                lastCaptureWasEmpty: defaults.bool(forKey: Key.lastCaptureWasEmpty))
        }
    }

    var categorySeedVersion: Int {
        get { defaults.integer(forKey: Key.categorySeedVersion) }
        nonmutating set { defaults.set(newValue, forKey: Key.categorySeedVersion) }
    }
}
