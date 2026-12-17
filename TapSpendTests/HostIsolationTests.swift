import Foundation
import Testing
@testable import TapSpend

/// The unit tests run inside the real app in the same simulator. These tests prove the app left
/// its real store and preferences alone and that no test wrote to them.
@Suite("Test host isolation")
struct HostIsolationTests {
    @Test func theSchemeMarksTheProcessAsAUnitTestHost() {
        #expect(RuntimeEnvironment.isHostedByUnitTests)
    }

    @Test func noTestWroteTapSpendKeysToTheRealPreferences() {
        _ = LiveDomainGuard.baseline
        let added = LiveDomainGuard.tapSpendKeys().subtracting(LiveDomainGuard.baseline)
        #expect(added.isEmpty, "tests wrote to the real preferences: \(added.sorted())")
    }

    @Test func isolatedPreferencesDoNotWriteToTheRealDomain() {
        let before = LiveDomainGuard.tapSpendKeys()
        let preferences = TestStore.isolatedPreferences()
        preferences.lastAutomatedCapture = Date()
        preferences.completedOnboardingSteps = 2
        #expect(LiveDomainGuard.tapSpendKeys() == before)
    }
}
