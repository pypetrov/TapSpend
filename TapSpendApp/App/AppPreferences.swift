import ExpenseCore
import Foundation

/// Typed access to the few settings stored in `UserDefaults`.
///
/// All keys are namespaced. The wrapper takes the `UserDefaults` instance as a
/// parameter so tests can use an isolated suite.
struct AppPreferences: @unchecked Sendable {
    private enum Key {
        static let onboardingStep = "tapspend.onboarding.completedStep"
        static let defaultCurrency = "tapspend.defaultCurrency"
        static let appLockEnabled = "tapspend.appLock.enabled"
        static let lastAutomatedCapture = "tapspend.lastAutomatedCapture"
        static let categorySeedVersion = "tapspend.categorySeedVersion"
    }

    /// EUR until the user picks another currency (requirement 17.1).
    static let fallbackCurrencyCode = "EUR"

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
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

    /// Disabled until the user turns it on (requirement 15.1).
    var isAppLockEnabled: Bool {
        get { defaults.bool(forKey: Key.appLockEnabled) }
        nonmutating set { defaults.set(newValue, forKey: Key.appLockEnabled) }
    }

    /// Time of the most recent automated capture, or nil if none has happened yet.
    var lastAutomatedCapture: Date? {
        get { defaults.object(forKey: Key.lastAutomatedCapture) as? Date }
        nonmutating set { defaults.set(newValue, forKey: Key.lastAutomatedCapture) }
    }

    /// What the automation guide, the Home reminder and Settings need to know about the automation.
    var automationSetup: AutomationSetupState {
        AutomationSetupState(lastCapture: lastAutomatedCapture)
    }

    var categorySeedVersion: Int {
        get { defaults.integer(forKey: Key.categorySeedVersion) }
        nonmutating set { defaults.set(newValue, forKey: Key.categorySeedVersion) }
    }
}
