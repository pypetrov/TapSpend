import ExpenseCore
import Foundation
import Testing
@testable import TapSpend

/// The capture-to-category recovery journey (task 8.8; requirements 6.4 to 6.7, 10.4, 10.11, 10.14,
/// 11.3 and 12.1) as one user would live it, on a real store.
///
/// Four payments arrive through the real `LogApplePayPaymentIntent.perform()`: a valid one, one with an
/// unreadable amount, one without a card and a duplicate of the valid one. The user skips every picker,
/// finds the payments in the Pending Inbox oldest first, files the first three from there, discards the
/// duplicate (with Undo inside five seconds, and without it after), and finally adds a manual expense.
/// After each step the suite checks what is stored, the app icon badge, the notifications and the
/// pending count Home and the Inbox show. Single behaviors are covered by the picker, discard/undo, inbox
/// and form suites; this one follows the whole path.
/// CI verifies this suite's result inside the full unit run (`scripts/ci/verify-capture-journey.sh`
/// looks it up by the name below); rename it only together with that script.
@MainActor
@Suite("Capture to category journey")
struct CaptureToCategoryJourneyTests {
    /// The four captured payments, oldest first.
    private struct Captures {
        let valid, invalidAmount, missingCard, duplicate: ExpenseSnapshot
        var all: [ExpenseSnapshot] { [valid, invalidAmount, missingCard, duplicate] }
    }

    /// The rig, the Inbox model Home and the Inbox read, and the Undo clock, with what the journey
    /// expects of the store, badge and notifications at each step.
    @MainActor
    private final class Journey {
        let rig: CaptureRig
        let clock: ManualUndoClock
        let inbox: PendingOverviewModel
        /// Every payment captured so far, including those since filed or discarded.
        private var known: [UUID] = []

        init(rig: CaptureRig, clock: ManualUndoClock) {
            self.rig = rig
            self.clock = clock
            inbox = PendingOverviewModel(store: LivePendingStore(dependencies: rig.dependencies))
        }

        var undo: UndoCenter { rig.session.undo }

        /// Logs a payment through the intent; the router must already have queued its picker.
        func capture(amount: String?, merchant: String, card: String?) async throws -> ExpenseSnapshot {
            let payment = try await rig.log(amount: amount, merchant: merchant, cardName: card).expense
            known.append(payment.id)
            #expect(rig.router.presented == .categoryPicker(payment.id))
            return payment
        }

        /// Selects the payment's Inbox row and opens the picker it leads to (requirement 11.3).
        func openFromInbox(_ payment: ExpenseSnapshot) async throws -> PickerFlow {
            let row = try #require(inbox.rows.first { $0.id == payment.id })
            let stored = try await rig.repository.expense(id: row.id)
            let flow = await PickerFlow.open(try #require(stored), on: rig)
            #expect(rig.router.presented == row.route)
            return flow
        }

        /// Discards in the picker and waits until the five-second Undo window is running.
        func discard(_ flow: PickerFlow) async {
            await flow.discard()
            #expect(await eventually { self.clock.sleeperCount == 1 })
        }

        /// What is stored, shown and announced now: exactly `pending` is stored, listed oldest first
        /// by the Inbox, counted by Home and the badge, and (unless `notified` says otherwise, as after
        /// an Undo, which does not post the notification again) has its notification.
        func expectPending(
            _ pending: [ExpenseSnapshot], notified: [ExpenseSnapshot]? = nil, sourceLocation: SourceLocation = #_sourceLocation
        ) async throws {
            let ids = pending.map(\.id)
            let notifiedIDs = (notified ?? pending).map(\.id)
            let stored = try await rig.pending()
            #expect(Set(stored.map(\.id)) == Set(ids), sourceLocation: sourceLocation)
            let listed = await eventually { self.inbox.rows.map(\.id) == ids && self.inbox.count == ids.count }
            #expect(listed, "the Inbox lists \(inbox.rows.count) payments, expected \(ids.count)", sourceLocation: sourceLocation)
            #expect(await rig.center.badges.last == ids.count, sourceLocation: sourceLocation)
            for id in known {
                let hasNotification = await rig.center.notification(for: id) != nil
                #expect(hasNotification == notifiedIDs.contains(id), sourceLocation: sourceLocation)
            }
        }
    }

    private func withJourney(_ body: (Journey) async throws -> Void) async throws {
        let clock = ManualUndoClock()
        let rig = try await CaptureRig.make(foreground: .unavailable, undoClock: clock)
        defer { rig.destroy() }
        let journey = Journey(rig: rig, clock: clock)
        try await observing({ await journey.inbox.observe() }, during: { try await body(journey) })
    }

    private var food: UUID { CategoryCatalog.category(forKey: "food")!.id }

    // MARK: - The journey

    @Test func capturedPaymentsAreRecoveredFromTheInboxFiledOrDiscardedAndAManualExpenseIsAdded() async throws {
        try await withJourney { journey in
            let captures = try await capturePayments(journey)
            try await skipEveryPicker(journey, captures)
            try await fileThePaymentWithAnUnreadableAmount(journey, captures)
            try await fileThePaymentWithoutACard(journey, captures)
            try await discardTheDuplicateAndUndoItOnlyInsideTheWindow(journey, captures)
            try await addAManualExpense(journey, captures)
        }
    }

    // MARK: - Steps

    /// 1. Each payment reaches the picker and is stored pending with a notification and the badge.
    private func capturePayments(_ journey: Journey) async throws -> Captures {
        let valid = try await journey.capture(amount: "€12.50", merchant: "Lidl", card: "UBB Visa")
        try await journey.expectPending([valid])
        let invalid = try await journey.capture(amount: "по договаряне", merchant: "Билла", card: "UBB Visa")
        try await journey.expectPending([valid, invalid])
        let missingCard = try await journey.capture(amount: "€3.00", merchant: "Кафе", card: nil)
        try await journey.expectPending([valid, invalid, missingCard])
        let duplicate = try await journey.capture(amount: "€12.50", merchant: "Lidl", card: "UBB Visa")
        let captures = Captures(valid: valid, invalidAmount: invalid, missingCard: missingCard, duplicate: duplicate)
        try await journey.expectPending(captures.all)
        #expect(invalid.money == nil && missingCard.cardID == nil)
        #expect(duplicate.isPossibleDuplicate && !valid.isPossibleDuplicate)
        return captures
    }

    /// 2. Skip closes each picker and changes nothing: all stay pending, listed oldest first.
    private func skipEveryPicker(_ journey: Journey, _ captures: Captures) async throws {
        for payment in captures.all {
            let flow = await PickerFlow.open(payment, on: journey.rig)
            flow.skip()
            #expect(!flow.isShowing && flow.closes == 1)
        }
        #expect(journey.undo.offer == nil)
        try await journey.expectPending(captures.all)
    }

    /// 3 and 4. From its Inbox row the user enters the missing amount, then files the payment.
    private func fileThePaymentWithAnUnreadableAmount(_ journey: Journey, _ captures: Captures) async throws {
        let flow = try await journey.openFromInbox(captures.invalidAmount)
        #expect(await flow.tap("food") == .amountRequired)
        #expect(await flow.enterAmount("8,20") == .saved)
        try await journey.expectPending(captures.all)
        #expect(await flow.tap("food") == nil)
        let filed = try #require(await flow.stored)
        #expect(filed.categoryID == food && filed.money == Money(amount: Decimal(string: "8.2")!, currency: .eur))
        try await journey.expectPending([captures.valid, captures.missingCard, captures.duplicate])
    }

    /// 5. From its Inbox row the user chooses the card, then files the payment.
    private func fileThePaymentWithoutACard(_ journey: Journey, _ captures: Captures) async throws {
        let flow = try await journey.openFromInbox(captures.missingCard)
        let cardID = try #require(captures.valid.cardID)
        #expect(await flow.chooseCard(cardID) == .saved)
        #expect(await flow.tap("food") == nil)
        let filed = try #require(await flow.stored)
        #expect(filed.categoryID == food && filed.cardID == cardID)
        try await journey.expectPending([captures.valid, captures.duplicate])
    }

    /// 6. The duplicate shows its warning; Discard, Undo inside five seconds restores it with the
    /// warning; Discard again and it is gone once the window ends.
    private func discardTheDuplicateAndUndoItOnlyInsideTheWindow(_ journey: Journey, _ captures: Captures) async throws {
        let pending = [captures.valid, captures.duplicate]
        let flow = try await journey.openFromInbox(captures.duplicate)
        #expect(flow.model.content?.isPossibleDuplicate == true)
        await journey.discard(flow)
        #expect(await flow.stored == nil && journey.undo.offer != nil)
        try await journey.expectPending([captures.valid])

        journey.clock.advance(by: .seconds(5) - .milliseconds(1))
        await journey.undo.undo()
        #expect(await flow.stored == captures.duplicate && journey.undo.offer == nil)
        try await journey.expectPending(pending, notified: [captures.valid])

        let reopened = try await journey.openFromInbox(captures.duplicate)
        #expect(reopened.model.content?.isPossibleDuplicate == true)
        await journey.discard(reopened)
        journey.clock.advance(by: .seconds(5))
        #expect(await eventually { journey.undo.offer == nil })
        await journey.undo.undo()
        #expect(await reopened.stored == nil)
        try await journey.expectPending([captures.valid])
    }

    /// 7. The manual fallback: an expense added by hand is filed at once and never pending.
    private func addAManualExpense(_ journey: Journey, _ captures: Captures) async throws {
        let form = ExpenseFormModel(
            store: LiveExpenseFormStore(dependencies: journey.rig.dependencies),
            mode: .add, defaultCurrency: .eur, locale: Locale(identifier: "en_US"))
        await form.retry()
        form.fields.amountText = "4.50"
        form.fields.categoryID = food
        #expect(await form.save())
        let all = try await journey.rig.repository.query(ExpenseQuery())
        let manual = try #require(all.first { $0.source == .manual })
        #expect(manual.categoryID == food && manual.money == Money(amount: Decimal(string: "4.5")!, currency: .eur))
        #expect(manual.categorizedAt != nil)
        try await journey.expectPending([captures.valid])
    }
}
