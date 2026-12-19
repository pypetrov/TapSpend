import ExpenseCore
import Foundation
import Testing
@testable import TapSpend
/// Requirements 11.1 to 11.4 on a real store: the Inbox rows are the pending payments oldest first,
/// follow the store live, describe what was and was not captured, open the right picker, and leave
/// the app icon badge equal to the pending count through the whole Inbox flow.
@MainActor
@Suite("Pending Inbox")
struct PendingInboxTests {
    private let us = MoneyFormatter(locale: Locale(identifier: "en_US"))
    private struct SilentHaptics: HapticFeedback {
        func success() {}
    }
    private func withModel(_ body: (PendingOverviewModel, CategoryFixture) async throws -> Void) async throws {
        let fixture = try await CategoryFixture.make()
        defer { fixture.destroy() }
        let model = PendingOverviewModel(store: LivePendingStore(expenses: fixture.repository, catalog: fixture.repository), formatter: us)
        try await observing({ await model.observe() }, during: { try await body(model, fixture) })
    }
    @discardableResult
    private func capture(
        _ merchant: String?, amount: String? = "10.00", card: String? = "Visa", at date: Date, in fixture: CategoryFixture
    ) async throws -> ExpenseSnapshot {
        try await fixture.repository.capture(
            CapturedPaymentInput(amount: amount, merchant: merchant, cardName: card), at: date, defaultCurrency: .eur
        ).expense
    }
    // MARK: - Ordering and live updates (11.2)
    @Test func rowsAreOldestFirstAndEqualDatesKeepAStableOrder() async throws {
        try await withModel { model, fixture in
            let noon = Date(timeIntervalSince1970: 50_000)
            let newest = try await capture("Newest", at: noon.addingTimeInterval(60), in: fixture)
            let tiedA = try await capture("Tied A", at: noon, in: fixture)
            let tiedB = try await capture("Tied B", at: noon, in: fixture)
            let oldest = try await capture("Oldest", at: noon.addingTimeInterval(-60), in: fixture)
            #expect(await eventually { model.rows.count == 4 })
            let tied = [tiedA, tiedB].sorted { $0.id.uuidString < $1.id.uuidString }.map(\.id)
            #expect(model.rows.map(\.id) == [oldest.id] + tied + [newest.id])
        }
    }
    @Test func aCapturedPaymentAppearsAndAFiledOneDisappears() async throws {
        try await withModel { model, fixture in
            let first = try await capture("First", at: Date(timeIntervalSince1970: 1_000), in: fixture)
            #expect(await eventually { model.rows.map(\.id) == [first.id] })
            let second = try await capture("Second", at: Date(timeIntervalSince1970: 2_000), in: fixture)
            #expect(await eventually { model.rows.map(\.id) == [first.id, second.id] })
            try await fixture.repository.assign(categoryID: fixture.builtIn("food").id, to: first.id, at: Date())
            #expect(await eventually { model.rows.map(\.id) == [second.id] })
        }
    }
    // MARK: - Row presentation
    @Test func aRowStatesTheAmountMerchantCardAndDateOfThePayment() async throws {
        try await withModel { model, fixture in
            let date = Date(timeIntervalSince1970: 3_000)
            let payment = try await capture("Lidl", amount: "12.50", card: "UBB Visa", at: date, in: fixture)
            #expect(await eventually { model.rows.count == 1 })
            let row = try #require(model.rows.first)
            #expect(row.id == payment.id)
            #expect(row.presentation.amount == .formatted("€12.50"))
            #expect(row.presentation.merchant == .named("Lidl"))
            #expect(row.presentation.card == .named("UBB Visa"))
            #expect(row.cardColorToken != nil)
            #expect(row.date == date)
        }
    }
    @Test func aRowNamesWhatWasNotCaptured() async throws {
        try await withModel { model, fixture in
            try await capture(nil, amount: nil, card: nil, at: Date(timeIntervalSince1970: 3_000), in: fixture)
            #expect(await eventually { model.rows.count == 1 })
            let row = try #require(model.rows.first)
            #expect(row.presentation.amount == .needsReview)
            #expect(row.presentation.merchant == .unknown)
            #expect(row.presentation.card == .none)
            #expect(row.cardColorToken == nil)
            #expect(row.text.amount == Bundle.main.localizedString(forKey: "capture.amount.needsReview", value: nil, table: nil))
            #expect(row.text.merchant == Bundle.main.localizedString(forKey: "capture.merchant.unknown", value: nil, table: nil))
            #expect(row.text.card == Bundle.main.localizedString(forKey: "capture.card.none", value: nil, table: nil))
        }
    }
    // MARK: - Wording
    @Test func theBannerCountsPaymentsInTheSingularAndPlural() {
        #expect(PendingText.banner(count: 1) == "1 payment needs a category")
        #expect(PendingText.banner(count: 5) == "5 payments need a category")
    }
    @Test func everyInboxKeyResolvesToRealText() {
        for key in PendingText.catalogKeys {
            let value = Bundle.main.localizedString(forKey: key, value: "MISSING", table: nil)
            #expect(value != "MISSING" && value != key, "\(key)")
        }
    }
    // MARK: - Selection (11.3)
    @Test func selectingARowOpensThatPaymentsPickerAndAGonePaymentOpensHome() async throws {
        let rig = try await CaptureRig.make(foreground: .unavailable)
        defer { rig.destroy() }
        let first = try await rig.log(merchant: "First").expense
        let second = try await rig.log(merchant: "Second").expense
        let model = PendingOverviewModel(store: LivePendingStore(dependencies: rig.dependencies))
        try await observing({ await model.observe() }, during: {
            #expect(await eventually { model.rows.count == 2 })
            let row = try #require(model.rows.first(where: { $0.id == second.id }))
            await rig.router.open(row.route)
            #expect(rig.router.presented == .categoryPicker(second.id))
            rig.router.dismiss()
            _ = try await rig.repository.discard(id: first.id)
            let stale = PendingRow(expense: first, card: nil)
            await rig.router.open(stale.route)
            #expect(rig.router.presented == nil)
        })
    }
    // MARK: - Badge (11.4)
    @Test func theBadgeEqualsThePendingCountThroughCaptureFilingDiscardAndUndo() async throws {
        let rig = try await CaptureRig.make(foreground: .unavailable, undoClock: ManualUndoClock())
        defer { rig.destroy() }
        let model = PendingOverviewModel(store: LivePendingStore(dependencies: rig.dependencies))
        try await observing({ await model.observe() }, during: {
            let first = try await rig.log(merchant: "First").expense
            let second = try await rig.log(merchant: "Second").expense
            #expect(await eventually { model.count == 2 })
            #expect(await rig.center.badges.last == 2)
            // File the first payment the way the Inbox flow does: open its picker from the row and choose a tile.
            let row = try #require(model.rows.first(where: { $0.id == first.id }))
            await rig.router.open(row.route)
            let picker = CategoryPickerModel(
                expenseID: first.id,
                store: LiveCategoryPickerStore(expenses: rig.dependencies.repository, catalog: try #require(rig.dependencies.quickSets))
            )
            await picker.retry()
            let completion = PickerCompletion(
                haptics: SilentHaptics(),
                dataDidChange: { [session = rig.session] in session.dataDidChange() },
                close: { [router = rig.router] in router.dismiss() }
            )
            _ = completion.finish(await picker.choose(rig.someCategoryID))
            #expect(await eventually { model.rows.map(\.id) == [second.id] })
            #expect(await rig.center.badges.last == 1)
            #expect(rig.router.presented == nil)
            // Discard the second, then undo.
            let discarded = try await rig.dependencies.repository.discard(id: second.id)
            rig.session.offerUndoOfDiscard(of: discarded, using: rig.dependencies.repository)
            #expect(await eventually { model.count == 0 })
            #expect(await rig.center.badges.last == 0)
            await rig.session.undo.undo()
            #expect(await eventually { model.rows.map(\.id) == [second.id] })
            #expect(await rig.center.badges.last == 1)
        })
    }
}
