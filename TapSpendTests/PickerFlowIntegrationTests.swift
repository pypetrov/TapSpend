import ExpenseCore
import Foundation
import Testing
@testable import TapSpend

/// Requirements 9.6, 10.3 to 10.6, 10.9, 10.12 to 10.16, 11.2 and 12.7 across whole flows on a real
/// store: payments logged through the real intent, the picker wired as the app wires it, the app's
/// session and Undo center, and a fake notification center. Single behaviors are in the model,
/// completion and Undo suites; these follow the user from capture to a filed payment.
@MainActor
@Suite("Picker flows")
struct PickerFlowIntegrationTests {
    private func id(_ key: String) -> UUID { CategoryCatalog.category(forKey: key)!.id }

    /// A rig whose payments wait behind a fallback notification, with a clock for the Undo window.
    private func withRig(_ body: (CaptureRig, ManualUndoClock) async throws -> Void) async throws {
        let clock = ManualUndoClock()
        let rig = try await CaptureRig.make(foreground: .unavailable, undoClock: clock)
        defer { rig.destroy() }
        try await body(rig, clock)
    }

    // MARK: - Missing amount and card (10.3, 10.15)

    @Test func aPaymentWithoutAnAmountIsFiledOnlyAfterTheAmountIsSavedAndATileTapped() async throws {
        try await withRig { rig, _ in
            let flow = await PickerFlow.open(try await rig.log(amount: nil).expense, on: rig)
            #expect(await flow.tap("food") == .amountRequired)
            #expect(flow.isShowing && flow.haptics.count == 0)
            #expect(await flow.enterAmount("abc") == .invalidAmount(.unreadable))
            #expect(await flow.stored?.money == nil)
            #expect(await flow.enterAmount("12,50") == .saved)
            // The amount alone files nothing (10.9): the payment is pending, notified and still open.
            let saved = try #require(await flow.stored)
            #expect(saved.money == Money(amount: Decimal(string: "12.5")!, currency: .eur) && saved.categoryID == nil)
            #expect(flow.isShowing && flow.haptics.count == 0)
            #expect(await rig.notification(for: flow.payment) != nil)
            #expect(await flow.tap("food") == nil)
            #expect(await flow.stored?.categoryID == id("food"))
            #expect(!flow.isShowing && flow.closes == 1 && flow.haptics.count == 1)
            #expect(await rig.notification(for: flow.payment) == nil)
            #expect(await rig.center.badges.last == 0)
        }
    }

    @Test func aPaymentWithoutACardListsTheCardsAndTheChosenCardsSetReplacesTheDefaultTiles() async throws {
        try await withRig { rig, _ in
            let known = try await rig.log(cardName: "UBB Visa").expense
            let cardID = try #require(known.cardID)
            try await rig.dependencies.quickSets!.applyQuickSet(.add(categoryID: id("pets"), to: .card(cardID)), at: Date())
            let flow = await PickerFlow.open(try await rig.log(cardName: nil).expense, on: rig)
            guard case .missing(let choices) = flow.model.content?.card else { Issue.record("expected a missing card"); return }
            #expect(choices.map(\.id) == [cardID])
            #expect(flow.tileIDs == CategoryCatalog.suggestedDefaultCategoryIDs)
            #expect(await flow.chooseCard(cardID) == .saved)
            // The card is linked and its own quick set shows; nothing is filed by choosing it.
            #expect(flow.tileIDs == [id("pets")])
            let linked = try #require(await flow.stored)
            #expect(linked.cardID == cardID && linked.categoryID == nil)
            #expect(flow.isShowing && flow.haptics.count == 0)
            #expect(await flow.tap("pets") == nil)
            #expect(await flow.stored?.categoryID == id("pets") && flow.closes == 1)
        }
    }

    // MARK: - Skip, Discard, Undo and the haptic (9.6, 10.5, 10.11 to 10.14)

    @Test func theHapticSoundsOnlyForTheTapThatFilesThroughSkipDiscardAndUndo() async throws {
        try await withRig { rig, clock in
            let payment = try await rig.log().expense
            let haptics = RecordingHaptics()
            let skipped = await PickerFlow.open(payment, on: rig, haptics: haptics)
            skipped.skip()
            #expect(!skipped.isShowing && skipped.closes == 1)
            #expect(await skipped.stored == payment && rig.session.undo.offer == nil)
            let discarding = await PickerFlow.open(payment, on: rig, haptics: haptics)
            await discarding.discard()
            #expect(await eventually { clock.sleeperCount == 1 })
            #expect(await discarding.stored == nil && rig.session.undo.offer != nil)
            await rig.session.undo.undo()
            #expect(await discarding.stored == payment)
            #expect(haptics.count == 0)
            let filing = await PickerFlow.open(payment, on: rig, haptics: haptics)
            await filing.tap("food")
            #expect(haptics.count == 1 && filing.closes == 1)
            #expect(await filing.stored?.categoryID == id("food"))
            #expect(await rig.center.badges == [1, 0, 1, 0])
        }
    }

    @Test func aDiscardedDuplicateComesBackWithItsWarning() async throws {
        try await withRig { rig, clock in
            _ = try await rig.log()
            let duplicate = try await rig.log().expense
            #expect(duplicate.isPossibleDuplicate)
            let discarding = await PickerFlow.open(duplicate, on: rig)
            await discarding.discard()
            #expect(await eventually { clock.sleeperCount == 1 })
            await rig.session.undo.undo()
            let reopened = await PickerFlow.open(duplicate, on: rig)
            #expect(reopened.model.content?.isPossibleDuplicate == true)
            #expect(await reopened.stored == duplicate)
        }
    }

    // MARK: - Pending Inbox (11.2, 11.3)

    @Test func discardingFromAnInboxRowsPickerAndUndoingKeepsTheInboxOldestFirst() async throws {
        try await withRig { rig, clock in
            let ids = [
                try await rig.log(merchant: "Oldest").expense.id,
                try await rig.log(merchant: "Middle").expense.id,
                try await rig.log(merchant: "Newest").expense.id,
            ]
            let inbox = PendingOverviewModel(store: LivePendingStore(dependencies: rig.dependencies))
            try await observing({ await inbox.observe() }, during: {
                #expect(await eventually { inbox.rows.map(\.id) == ids })
                // Selecting the row opens that payment's picker (11.3), which discards it.
                let middle = try #require(inbox.rows.first { $0.id == ids[1] })
                let payment = try #require(await rig.repository.expense(id: middle.id))
                let flow = await PickerFlow.open(payment, on: rig)
                #expect(rig.router.presented == middle.route)
                await flow.discard()
                #expect(await eventually { inbox.rows.map(\.id) == [ids[0], ids[2]] })
                #expect(await eventually { clock.sleeperCount == 1 })
                await rig.session.undo.undo()
                #expect(await eventually { inbox.rows.map(\.id) == ids })
                #expect(await rig.center.badges.last == 3)
            })
        }
    }

    // MARK: - Manual expenses reach observers without a restart (12.7)

    @Test func creatingEditingAndDeletingAManualExpenseReachesAnObserverLive() async throws {
        try await withRig { rig, _ in
            let store = LiveExpenseFormStore(dependencies: rig.dependencies)
            var amounts: [String?] = []
            try await observing({
                await observeStoreChanges(subscribe: { store.changes() }, reload: {
                    let all = (try? await rig.repository.query(ExpenseQuery())) ?? []
                    amounts = all.map { $0.money.map { DecimalCodec.encode($0.amount) } }
                })
            }, during: {
                #expect(await eventually { amounts.isEmpty })
                let form = ExpenseFormModel(store: store, mode: .add, defaultCurrency: .eur, locale: Locale(identifier: "en_US"))
                await form.retry()
                form.fields.amountText = "4.50"
                form.fields.categoryID = id("food")
                #expect(await form.save())
                #expect(await eventually { amounts == ["4.5"] })
                let stored = try await rig.repository.query(ExpenseQuery())
                let created = try #require(stored.first)
                let editing = ExpenseFormModel(store: store, mode: .edit(created.id), defaultCurrency: .eur, locale: Locale(identifier: "en_US"))
                await editing.retry()
                editing.fields.amountText = "6.00"
                #expect(await editing.save())
                #expect(await eventually { amounts == ["6"] })
                #expect(await editing.delete())
                #expect(await eventually { amounts.isEmpty })
            })
        }
    }
}
