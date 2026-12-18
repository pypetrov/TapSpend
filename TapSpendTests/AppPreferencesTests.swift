import Foundation
import Testing
@testable import TapSpend

@Suite("AppPreferences")
struct AppPreferencesTests {
    private func makePreferences() -> AppPreferences {
        let suite = "tapspend.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return AppPreferences(defaults: defaults)
    }

    @Test func defaultsMatchTheSpecification() {
        let prefs = makePreferences()
        #expect(prefs.defaultCurrencyCode == "EUR")
        #expect(prefs.isAppLockEnabled == false)
        #expect(prefs.completedOnboardingSteps == 0)
        #expect(prefs.lastAutomatedCapture == nil)
        #expect(prefs.categorySeedVersion == 0)
    }

    @Test func theTypedDefaultCurrencyFollowsTheStoredCodeAndFallsBackToEuro() {
        let prefs = makePreferences()
        #expect(prefs.defaultCurrency == .eur)
        prefs.defaultCurrency = .gbp
        #expect(prefs.defaultCurrencyCode == "GBP")
        prefs.defaultCurrencyCode = "nonsense"
        #expect(prefs.defaultCurrency == .eur)
    }

    @Test func valuesRoundTrip() {
        let prefs = makePreferences()
        let moment = Date(timeIntervalSince1970: 1_800_000_000)
        prefs.defaultCurrencyCode = "USD"
        prefs.isAppLockEnabled = true
        prefs.completedOnboardingSteps = 3
        prefs.lastAutomatedCapture = moment
        prefs.categorySeedVersion = 2
        #expect(prefs.defaultCurrencyCode == "USD")
        #expect(prefs.isAppLockEnabled)
        #expect(prefs.completedOnboardingSteps == 3)
        #expect(prefs.lastAutomatedCapture == moment)
        #expect(prefs.categorySeedVersion == 2)
    }

    @Test func negativeOnboardingStepsAreClampedToZero() {
        let prefs = makePreferences()
        prefs.completedOnboardingSteps = -4
        #expect(prefs.completedOnboardingSteps == 0)
    }
}
