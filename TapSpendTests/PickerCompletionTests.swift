import ExpenseCore
import Foundation
import Testing
@testable import TapSpend
/// Requirements 10.4 to 10.6 and 12.7: choosing a category files the payment, gives the haptic,
/// closes the picker, removes the notification and refreshes the pending count, on a real store.
@MainActor
@Suite("Picker completion")
struct PickerCompletionTests {
    private static let chosenAt = Date(timeIntervalSince1970: 1_900_000_000)
    private var food: UUID { CategoryCatalog.category(forKey: "food")!.id }
    /// Counts what the completion did, in place of the device haptic and the router.
    @MainActor
    private final class Recorder: HapticFeedback {
        var haptics = 0
        var closes = 0
        var dataChanges = 0
        func success() { haptics += 1 }
    }
    private struct Harness {
        let model: CategoryPickerModel
        let completion: PickerCompletion
        let recorder: Recorder
        let payment: ExpenseSnapshot
    }
    private func withHarness(
        amount: String? = "12.50", _ body: (CaptureRig, Harness) async throws -> Void
    ) async throws {
        // The app cannot come to the foreground, so the payment waits behind a fallback notification
        // (requirement 9), the state the picker is normally opened from.
        let rig = try await CaptureRig.make(foreground: .unavailable)
        defer { rig.destroy() }
        let payment = try await rig.log(amount: amount).expense
        let recorder = Recorder()
        let chosenAt = Self.chosenAt
        let model = CategoryPickerModel(
            expenseID: payment.id,
            store: LiveCategoryPickerStore(expenses: rig.dependencies.repository, catalog: rig.dependencies.quickSets!),
            now: { chosenAt }
        )
        await model.retry()
        let completion = PickerCompletion(
            haptics: recorder,
            dataDidChange: { [recorder, session = rig.session] in
                recorder.dataChanges += 1
                session.dataDidChange()
            },
            close: { [recorder, router = rig.router] in
                recorder.closes += 1
                router.dismiss()
            }
        )
        try await body(rig, Harness(model: model, completion: completion, recorder: recorder, payment: payment))
    }
    @Test func aChosenCategoryIsFiledAtTheClockTimeThenFeedbackAndCloseFollowOnce() async throws {
        try await withHarness { rig, h in
            let notice = h.completion.finish(await h.model.choose(food))
            #expect(notice == nil)
            let stored = try await rig.repository.expense(id: h.payment.id)
            #expect(stored?.categoryID == food && stored?.categorizedAt == Self.chosenAt)
            #expect(h.recorder.haptics == 1 && h.recorder.closes == 1 && h.recorder.dataChanges == 1)
        }
    }
    @Test func filingRemovesTheNotificationAndLowersTheBadge() async throws {
        try await withHarness { rig, h in
            #expect(await rig.notification(for: h.payment) != nil)
            h.completion.finish(await h.model.choose(food))
            #expect(await rig.notification(for: h.payment) == nil)
            #expect(await rig.center.badges.last == 0)
        }
    }
    @Test func theHomePendingCountFollowsTheChangeWithoutARestart() async throws {
        try await withHarness { rig, h in
            let store = LiveCategoryPickerStore(expenses: rig.dependencies.repository, catalog: rig.dependencies.quickSets!)
            var pending: Int?
            let tokenBefore = rig.session.refreshToken
            try await observing({
                await observeStoreChanges(subscribe: { store.changes() }, reload: {
                    pending = (try? await rig.repository.pending())?.count
                })
            }, during: {
                #expect(await eventually { pending == 1 })
                h.completion.finish(await h.model.choose(food))
                #expect(await eventually { pending == 0 })
            })
            #expect(rig.session.refreshToken != tokenBefore)
        }
    }
    @Test func aSecondTapWhileSavingAssignsOnce() async throws {
        try await withHarness { rig, h in
            async let first = h.model.choose(food)
            async let second = h.model.choose(food)
            let results = await [first, second]
            #expect(results.filter { $0 == .assigned }.count == 1)
            #expect(results.contains(.ignored))
            for result in results { h.completion.finish(result) }
            #expect(h.recorder.haptics == 1 && h.recorder.closes == 1)
            #expect(await rig.center.badges.filter { $0 == 0 }.count == 1)
        }
    }
    @Test func aLateResultAfterTheCloseDoesNothing() async throws {
        try await withHarness { _, h in
            h.completion.finish(.assigned)
            h.completion.finish(.assigned)
            #expect(h.recorder.haptics == 1 && h.recorder.closes == 1)
        }
    }
    @Test func failuresKeepThePickerOpenWithoutFeedback() async throws {
        try await withHarness(amount: nil) { rig, h in
            #expect(h.completion.finish(await h.model.choose(food)) == .amountRequired)
            #expect(h.completion.finish(.categoryUnavailable) == .categoryUnavailable)
            #expect(h.completion.finish(.failed) == .saveFailed)
            #expect(h.completion.finish(.ignored) == nil)
            #expect(h.recorder.haptics == 0 && h.recorder.closes == 0 && h.recorder.dataChanges == 0)
            let stored = try await rig.repository.expense(id: h.payment.id)
            #expect(stored?.categoryID == nil)
        }
    }
    @Test func aDeletedPaymentClosesThePickerToHomeWithoutAHaptic() async throws {
        try await withHarness { rig, h in
            await rig.router.open(.categoryPicker(h.payment.id))
            #expect(rig.router.presented == .categoryPicker(h.payment.id))
            try await rig.repository.delete(id: h.payment.id)
            let notice = h.completion.finish(await h.model.choose(food))
            #expect(notice == nil)
            #expect(rig.router.presented == nil)
            #expect(h.recorder.haptics == 0 && h.recorder.closes == 1)
        }
    }
}
