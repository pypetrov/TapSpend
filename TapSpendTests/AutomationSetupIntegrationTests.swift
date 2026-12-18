import ExpenseCore
import Foundation
import Testing
@testable import TapSpend

/// Requirements 5.4 and 5.5 through the real capture intent: when the Home reminder goes away and
/// what Settings then shows. The state type itself is covered by `AutomationSetupStateTests`.
@MainActor
@Suite("Automation setup integration")
struct AutomationSetupIntegrationTests {
    @Test func theReminderStaysUntilTheFirstAutomatedCaptureAndStaysGoneAfterARelaunch() async throws {
        let rig = try await CaptureRig.make()
        defer { rig.destroy() }
        #expect(rig.preferences.automationSetup.needsSetupReminder)
        #expect(rig.preferences.automationSetup.lastCaptureText() == nil)

        _ = try await rig.repository.saveManual(
            ExpenseDraft(money: Money(amount: 3, currency: .eur), categoryID: rig.someCategoryID, paymentDate: Date()),
            at: Date()
        )
        #expect(rig.preferences.automationSetup.needsSetupReminder, "A manual expense is not an automated capture")

        _ = try await rig.log()
        let setup = rig.preferences.automationSetup
        #expect(!setup.needsSetupReminder)
        #expect(setup.lastCaptureText() != nil)

        try await rig.relaunch()
        #expect(rig.dependencies.preferences.automationSetup == setup)
    }
}
