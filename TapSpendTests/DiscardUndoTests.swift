import ExpenseCore
import Foundation
import Testing
@testable import TapSpend

/// Requirements 9.6 and 10.11 to 10.14 on a real store with the app's notifying repository: Skip keeps
/// the payment pending with its notification, Discard deletes it and removes the notification, and
/// Undo inside the five-second window restores the same payment, badge and Home count.
@MainActor
@Suite("Skip, discard and undo")
struct DiscardUndoTests {
    @MainActor
    private final class Recorder: HapticFeedback {
        var haptics = 0
        var closes = 0
        func success() { haptics += 1 }
    }
    @MainActor
    private struct Harness {
        let rig: CaptureRig
        let clock: ManualUndoClock
        let model: CategoryPickerModel
        let completion: PickerCompletion
        let recorder: Recorder
        let payment: ExpenseSnapshot
        var undo: UndoCenter { rig.session.undo }
        /// The stored payment, or nil once it is deleted.
        var stored: ExpenseSnapshot? {
            get async { try? await rig.repository.expense(id: payment.id) }
        }
        /// The Home pending count and the change token Home reloads on.
        var homeCount: Int { get async { (try? await rig.pending().count) ?? -1 } }
    }
    private func withHarness(_ body: (Harness) async throws -> Void) async throws {
        let clock = ManualUndoClock()
        let rig = try await CaptureRig.make(foreground: .unavailable, undoClock: clock)
        defer { rig.destroy() }
        let payment = try await rig.log().expense
        let recorder = Recorder()
        let model = CategoryPickerModel(
            expenseID: payment.id,
            store: LiveCategoryPickerStore(expenses: rig.dependencies.repository, catalog: rig.dependencies.quickSets!)
        )
        await model.retry()
        let completion = PickerCompletion(
            haptics: recorder,
            dataDidChange: { [session = rig.session] in session.dataDidChange() },
            close: { [recorder, router = rig.router] in
                recorder.closes += 1
                router.dismiss()
            },
            offerUndo: { [session = rig.session, repository = rig.dependencies.repository] snapshot in
                session.offerUndoOfDiscard(of: snapshot, using: repository)
            }
        )
        try await body(Harness(rig: rig, clock: clock, model: model, completion: completion, recorder: recorder, payment: payment))
    }
    /// Discards the harness's payment the way the screen does, and waits until the Undo window is running.
    private func discard(_ h: Harness) async {
        h.completion.finishDiscard(await h.model.discard())
        #expect(await eventually { h.clock.sleeperCount == 1 })
    }

    // MARK: - Skip

    @Test func skippingClosesThePickerAndKeepsThePaymentPendingWithItsNotification() async throws {
        try await withHarness { h in
            let tokenBefore = h.rig.session.refreshToken
            h.completion.skip()
            h.completion.skip()
            #expect(h.recorder.closes == 1 && h.recorder.haptics == 0)
            #expect(await h.stored == h.payment)
            #expect(await h.homeCount == 1)
            #expect(await h.rig.notification(for: h.payment) != nil)
            #expect(await h.rig.center.badges == [1])
            #expect(h.undo.offer == nil)
            #expect(h.rig.session.refreshToken == tokenBefore)
        }
    }

    // MARK: - Discard

    @Test func discardingDeletesThePaymentClosesThePickerAndOffersUndo() async throws {
        try await withHarness { h in
            let tokenBefore = h.rig.session.refreshToken
            await discard(h)
            #expect(await h.stored == nil)
            #expect(h.recorder.closes == 1 && h.recorder.haptics == 0)
            #expect(await h.homeCount == 0)
            #expect(h.rig.session.refreshToken != tokenBefore)
            #expect(h.undo.offer != nil)
        }
    }

    @Test func discardingRemovesTheNotificationAtOnceAndLowersTheBadge() async throws {
        try await withHarness { h in
            #expect(await h.rig.notification(for: h.payment) != nil)
            await discard(h)
            // Requirement 9.6: removed when the payment is discarded, while Undo is still on offer.
            #expect(h.undo.offer != nil)
            #expect(await h.rig.notification(for: h.payment) == nil)
            #expect(await h.rig.center.badges == [1, 0])
        }
    }

    @Test func aDiscardAfterThePickerClosedDoesNothing() async throws {
        try await withHarness { h in
            h.completion.skip()
            #expect(h.completion.finishDiscard(.discarded(h.payment)) == nil)
            #expect(h.undo.offer == nil && h.recorder.closes == 1)
        }
    }

    // MARK: - Undo

    @Test func undoInsideTheWindowRestoresTheSamePaymentWithEveryOriginalValue() async throws {
        try await withHarness { h in
            await discard(h)
            let tokenAfterDiscard = h.rig.session.refreshToken
            h.clock.advance(by: .seconds(5) - .milliseconds(1))
            try await Task.sleep(for: .milliseconds(50))
            #expect(h.undo.offer != nil)
            await h.undo.undo()
            #expect(await h.stored == h.payment)
            #expect(h.undo.offer == nil)
            #expect(await h.homeCount == 1)
            #expect(h.rig.session.refreshToken != tokenAfterDiscard)
            #expect(await h.rig.center.badges == [1, 0, 1])
        }
    }

    @Test func undoDoesNotPostTheRemovedNotificationAgain() async throws {
        try await withHarness { h in
            await discard(h)
            await h.undo.undo()
            #expect(await h.rig.notification(for: h.payment) == nil)
            let pending = try await h.rig.pending()
            #expect(pending.map(\.id) == [h.payment.id])
        }
    }

    @Test func atExactlyFiveSecondsTheOfferAndThePaymentAreGone() async throws {
        try await withHarness { h in
            await discard(h)
            h.clock.advance(by: .seconds(5))
            #expect(await eventually { h.undo.offer == nil })
            await h.undo.undo()
            #expect(await h.stored == nil)
            #expect(await h.homeCount == 0)
            // Nothing changed when the window ended: the notification stays removed and the badge stays 0.
            #expect(await h.rig.notification(for: h.payment) == nil)
            #expect(await h.rig.center.badges == [1, 0])
        }
    }

    @Test func undoAfterTheWindowLeavesThePaymentDeleted() async throws {
        try await withHarness { h in
            await discard(h)
            h.clock.advance(by: .seconds(6))
            #expect(await eventually { h.undo.offer == nil })
            await h.undo.undo()
            #expect(await h.stored == nil)
        }
    }
}
