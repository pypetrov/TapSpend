import ExpenseCore
import Foundation
import Testing
@testable import TapSpend

#if DEBUG
/// Requirements 10.4 to 10.6 and 12.7 on the data the UI test opens: the `fourTiles` fixture, stored
/// the way the app stores it and filed through the app's own notifying repository, badge updater and
/// notification center (a fake one). It pins that choosing a tile ends in `.assigned` within a
/// bounded time and closes the picker, so a UI test that finds the picker still open is not the
/// model's doing.
@MainActor
@Suite("Picker fixture choose")
struct PickerFixtureChooseTests {
    private struct SilentHaptics: HapticFeedback {
        func success() {}
    }

    @Test func choosingFoodInTheFourTilesFixtureFilesThePaymentAndClosesThePicker() async throws {
        let rig = try await CaptureRig.make()
        defer { rig.destroy() }
        let dependencies = rig.dependencies
        let expenseID = try await PickerFixture.seed(
            try #require(PickerFixture.Scenario.named("fourTiles")), in: dependencies, report: PickerFixture.Report())
        await rig.router.open(.categoryPicker(expenseID))
        #expect(rig.router.presented == .categoryPicker(expenseID))

        // Built the way `CategoryPickerScreen` builds them.
        let model = CategoryPickerModel(
            expenseID: expenseID,
            store: LiveCategoryPickerStore(dependencies: dependencies),
            defaultCurrency: dependencies.preferences.defaultCurrency
        )
        let completion = PickerCompletion(
            haptics: SilentHaptics(),
            dataDidChange: { [session = rig.session] in session.dataDidChange() },
            close: { [router = rig.router] in router.dismiss() }
        )
        await model.retry()
        let food = try #require(CategoryCatalog.category(forKey: "food")).id

        let result = await answer(within: .seconds(10), fallback: nil as CategoryPickerModel.ChooseResult?) {
            await model.choose(food)
        }
        #expect(result == .assigned, "choose ended with \(String(describing: result)); nil means it never returned")
        completion.finish(result ?? .failed)

        let stored = try await rig.repository.expense(id: expenseID)
        #expect(stored?.categoryID == food)
        #expect(stored?.categorizedAt != nil)
        #expect(try await rig.pending().isEmpty)
        #expect(await rig.center.badges.last == 0)
        #expect(rig.router.presented == nil)
    }
}
#endif
