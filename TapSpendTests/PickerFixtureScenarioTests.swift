import ExpenseCore
import Foundation
import Testing
@testable import TapSpend

#if DEBUG
/// The UI tests' extra fixture scenarios store what their UI tests expect, so a UI failure is not a data failure.
@MainActor
@Suite("Picker fixture scenarios")
struct PickerFixtureScenarioTests {
    private func seeded(_ name: String, on rig: CaptureRig) async throws -> (PickerFixture.Scenario, ExpenseSnapshot) {
        let scenario = try #require(PickerFixture.Scenario.named(name))
        let id = try await PickerFixture.seed(scenario, in: rig.dependencies, report: PickerFixture.Report())
        let stored = try await rig.repository.expense(id: id)
        return (scenario, try #require(stored))
    }

    @Test func missingAmountAndCardStoresAPendingPaymentWithNeither() async throws {
        let rig = try await CaptureRig.make()
        defer { rig.destroy() }
        let (scenario, payment) = try await seeded("missingAmountAndCard", on: rig)
        #expect(payment.money == nil && payment.cardID == nil && payment.isPending)
        #expect(scenario.route(for: payment.id) == .categoryPicker(payment.id))
    }

    @Test func unreadableAmountStoresAPendingPaymentWithTheRawText() async throws {
        let rig = try await CaptureRig.make()
        defer { rig.destroy() }
        let (_, payment) = try await seeded("unreadableAmount", on: rig)
        #expect(payment.money == nil && payment.isPending)
        #expect(payment.rawAmountText == PickerFixture.unreadableAmountText)
    }
    @Test func editFiledStoresAFiledPaymentAndOpensItsForm() async throws {
        let rig = try await CaptureRig.make()
        defer { rig.destroy() }
        let (scenario, payment) = try await seeded("editFiled", on: rig)
        #expect(payment.categoryID == CategoryCatalog.category(forKey: "food")?.id && !payment.isPending)
        #expect(payment.merchant == "Edit Cafe" && payment.money?.currency == .eur)
        #expect(scenario.route(for: payment.id) == .editExpense(payment.id))
        // The route opens, as the shell does for the UI test.
        await rig.router.open(scenario.route(for: payment.id))
        #expect(rig.router.presented == .editExpense(payment.id))
    }
}
#endif
