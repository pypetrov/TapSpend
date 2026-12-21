import ExpenseCore
import Foundation
import Testing
@testable import TapSpend
/// Requirements 23.3 to 23.5 and 5.4 for Home's automation banner, through the real capture intent on a
/// real store: which banner shows, that it follows captures made while Home is open, and that it opens the guide.
@MainActor
@Suite("Automation setup model")
struct AutomationSetupModelTests {
    /// Runs `body` with a model over the rig's preferences that is observing them, as Home does.
    private func observingModel(
        of rig: CaptureRig, _ body: (AutomationSetupModel) async throws -> Void
    ) async throws {
        let model = AutomationSetupModel(preferences: rig.dependencies.preferences)
        try await observing({ await model.observe() }, during: { try await body(model) })
    }
    @Test func anEmptyCaptureReplacesTheSetupReminderWithTheWarning() async throws {
        let rig = try await CaptureRig.make()
        defer { rig.destroy() }
        try await observingModel(of: rig) { model in
            #expect(model.banner == .setupReminder)
            _ = try await rig.log(amount: nil, merchant: " ", cardName: "", walletLabel: "Groceries")
            #expect(await eventually { model.banner == .emptyCaptureWarning })
        }
    }
    @Test func aFollowingFullCaptureHidesTheWarning() async throws {
        let rig = try await CaptureRig.make()
        defer { rig.destroy() }
        try await observingModel(of: rig) { model in
            _ = try await rig.log(amount: nil, merchant: nil, cardName: nil)
            #expect(await eventually { model.banner == .emptyCaptureWarning })
            _ = try await rig.log()
            #expect(await eventually { model.banner == nil })
        }
    }
    @Test func aPartialCaptureHidesTheWarning() async throws {
        let rig = try await CaptureRig.make()
        defer { rig.destroy() }
        try await observingModel(of: rig) { model in
            _ = try await rig.log(amount: nil, merchant: nil, cardName: nil)
            #expect(await eventually { model.banner == .emptyCaptureWarning })
            _ = try await rig.log(amount: nil, merchant: "Lidl", cardName: nil)
            #expect(await eventually { model.banner == nil })
        }
    }
    @Test func aManualExpenseDoesNotChangeTheBanner() async throws {
        let rig = try await CaptureRig.make()
        defer { rig.destroy() }
        let draft = ExpenseDraft(money: Money(amount: 3, currency: .eur), categoryID: rig.someCategoryID, paymentDate: Date())
        try await observingModel(of: rig) { model in
            _ = try await rig.repository.saveManual(draft, at: Date())
            #expect(model.banner == .setupReminder, "A manual expense is not an automated capture")
            _ = try await rig.log(amount: nil, merchant: nil, cardName: nil)
            #expect(await eventually { model.banner == .emptyCaptureWarning })
            _ = try await rig.repository.saveManual(draft, at: Date())
            #expect(model.banner == .emptyCaptureWarning, "A manual expense does not clear the warning")
        }
    }
    @Test func theBannerFollowsACaptureWhileObservedWithoutADataChangeOrRelaunch() async throws {
        let rig = try await CaptureRig.make()
        defer { rig.destroy() }
        let tokenBefore = rig.session.refreshToken
        try await observingModel(of: rig) { model in
            _ = try await rig.log(amount: nil, merchant: nil, cardName: nil)
            #expect(await eventually { model.banner == .emptyCaptureWarning })
            _ = try await rig.log()
            #expect(await eventually { model.banner == nil })
        }
        #expect(rig.session.refreshToken == tokenBefore)
    }
    @Test func aCaptureWhileNotObservedIsFoundWhenObservingStarts() async throws {
        let rig = try await CaptureRig.make()
        defer { rig.destroy() }
        let model = AutomationSetupModel(preferences: rig.dependencies.preferences)
        _ = try await rig.log(amount: nil, merchant: nil, cardName: nil)
        #expect(model.banner == .setupReminder, "Nothing re-reads the preferences before observe()")
        try await observing({ await model.observe() }, during: {
            #expect(await eventually { model.banner == .emptyCaptureWarning })
        })
    }
    @Test func aNewModelStartsFromTheRecordedStateAfterARelaunch() async throws {
        let rig = try await CaptureRig.make()
        defer { rig.destroy() }
        _ = try await rig.log(amount: nil, merchant: nil, cardName: nil)
        try await rig.relaunch()
        #expect(AutomationSetupModel(preferences: rig.dependencies.preferences).banner == .emptyCaptureWarning)
    }
    @Test func bothBannersOpenTheGuide() async throws {
        let rig = try await CaptureRig.make()
        defer { rig.destroy() }
        let model = AutomationSetupModel(preferences: rig.dependencies.preferences)
        #expect(!model.isGuidePresented)
        model.openGuide()
        #expect(model.isGuidePresented, "The setup reminder opens the guide")
        model.isGuidePresented = false
        _ = try await rig.log(amount: nil, merchant: nil, cardName: nil)
        try await observing({ await model.observe() }, during: {
            #expect(await eventually { model.banner == .emptyCaptureWarning })
            model.openGuide()
            #expect(model.isGuidePresented, "The empty-capture warning opens the guide")
        })
    }
}
