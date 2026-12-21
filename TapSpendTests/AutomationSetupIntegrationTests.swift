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

    @Test func anEmptyCaptureRaisesTheWarningAndAFollowingFullCaptureClearsIt() async throws {
        let rig = try await CaptureRig.make()
        defer { rig.destroy() }
        #expect(!rig.preferences.automationSetup.showsEmptyCaptureWarning)
        _ = try await rig.log(amount: nil, merchant: " \u{00A0}", cardName: "", walletLabel: "Groceries")
        #expect(rig.preferences.automationSetup.showsEmptyCaptureWarning, "A wallet label alone is still empty")
        #expect(rig.preferences.automationSetup.lastCapture != nil)
        try await rig.relaunch()
        #expect(rig.dependencies.preferences.automationSetup.showsEmptyCaptureWarning, "The flag survives a relaunch")
        _ = try await rig.log()
        #expect(!rig.preferences.automationSetup.showsEmptyCaptureWarning)
    }

    @Test func aPartialCaptureClearsTheWarningToo() async throws {
        let rig = try await CaptureRig.make()
        defer { rig.destroy() }
        _ = try await rig.log(amount: nil, merchant: nil, cardName: nil)
        _ = try await rig.log(amount: nil, merchant: "Lidl", cardName: nil)
        #expect(!rig.preferences.automationSetup.showsEmptyCaptureWarning)
    }

    @Test func aManualExpenseNeverChangesTheWarning() async throws {
        let rig = try await CaptureRig.make()
        defer { rig.destroy() }
        let draft = ExpenseDraft(money: Money(amount: 3, currency: .eur), categoryID: rig.someCategoryID, paymentDate: Date())
        _ = try await rig.log(amount: nil, merchant: nil, cardName: nil)
        let before = rig.preferences.automationSetup
        _ = try await rig.repository.saveManual(draft, at: Date())
        #expect(rig.preferences.automationSetup == before)
        #expect(before.showsEmptyCaptureWarning)
        _ = try await rig.log()
        let cleared = rig.preferences.automationSetup
        _ = try await rig.repository.saveManual(draft, at: Date())
        #expect(rig.preferences.automationSetup == cleared)
        #expect(!cleared.showsEmptyCaptureWarning)
    }
}
