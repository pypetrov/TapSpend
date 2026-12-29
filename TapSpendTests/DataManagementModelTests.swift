import ExpenseCore
import Foundation
import Testing
@testable import TapSpend

/// A store whose every command fails, to show that a refused save reports a failure and changes nothing else.
private struct FailingData: DataManaging {
    func countExpenses(in interval: DateInterval) async throws -> Int { throw TestFailure() }
    func deleteExpenses(ids: Set<UUID>) async throws -> DestructiveReceipt { throw TestFailure() }
    func deleteExpenses(in interval: DateInterval) async throws -> DestructiveReceipt { throw TestFailure() }
    func deleteCard(id: UUID, at date: Date) async throws -> DestructiveReceipt { throw TestFailure() }
    func resetAllData(at date: Date) async throws -> DestructiveReceipt { throw TestFailure() }
    func snapshotAll(at date: Date, appVersion: String) async throws -> BackupDocument { throw TestFailure() }
    func restore(_ document: BackupDocument, at date: Date) async throws -> DestructiveReceipt { throw TestFailure() }
}

/// Requirements 25.3, 25.4, 25.12, 25.13 and 25.18 through the Data management view models, on a real store.
@MainActor
@Suite("Data management models")
struct DataManagementModelTests {
    private var epoch: Date { Date(timeIntervalSince1970: 1_800_000_000) }

    private final class Counter: @unchecked Sendable { var value = 0 }

    private func withRig(
        _ body: (CaptureRig, DestructiveActionCoordinator, Counter) async throws -> Void
    ) async throws {
        let rig = try await CaptureRig.make(foreground: .unavailable)
        defer { rig.destroy() }
        try await body(rig, try #require(rig.dependencies.destructive), Counter())
    }

    private func failingCoordinator(_ rig: CaptureRig) -> DestructiveActionCoordinator {
        DestructiveActionCoordinator(
            data: FailingData(), notifications: NotificationClient(center: rig.center), badge: rig.dependencies.pendingBadge!)
    }

    // MARK: Selection

    @Test func theSelectionListShowsEveryPaymentNewestFirstAndDeletesTheSelectedOnes() async throws {
        try await withRig { rig, coordinator, changes in
            let older = try await rig.log(amount: "1.00", merchant: "Old", cardName: "UBB Visa").expense
            let newer = try await rig.log(amount: "2.00", merchant: "New", cardName: nil).expense
            let model = PaymentSelectionModel(
                expenses: rig.repository, cards: rig.dependencies.cards!, coordinator: coordinator,
                formatter: MoneyFormatter(locale: Locale(identifier: "en_US")), onChange: { changes.value += 1 })
            try await observing({ await model.observe() }, during: {
                #expect(await eventually { model.rows.count == 2 })
                #expect(Set(model.rows.map(\.id)) == [older.id, newer.id])
                #expect(model.rows.first { $0.id == older.id }?.detail == "€1.00 · UBB Visa")
                #expect(model.rows.first { $0.id == newer.id }?.detail == "€2.00 · No card")
                model.selection = [older.id]
                #expect(model.selectedCount == 1)
                let deleted = await model.deleteSelected()
                #expect(deleted)
                #expect(model.result == .deleted(1))
                #expect(model.selection.isEmpty)
                #expect(changes.value == 1)
                #expect(await eventually { model.rows.map(\.id) == [newer.id] })
            })
        }
    }

    @Test func aSelectionOfNothingDeletesNothing() async throws {
        try await withRig { rig, coordinator, changes in
            let model = PaymentSelectionModel(
                expenses: rig.repository, cards: rig.dependencies.cards!, coordinator: coordinator, onChange: { changes.value += 1 })
            let deleted = await model.deleteSelected()
            #expect(!deleted && model.result == nil && changes.value == 0)
        }
    }

    @Test func aFailedDeletionKeepsThePaymentsAndTheSelectionAndReportsIt() async throws {
        try await withRig { rig, _, changes in
            let payment = try await rig.log().expense
            let model = PaymentSelectionModel(
                expenses: rig.repository, cards: rig.dependencies.cards!, coordinator: failingCoordinator(rig),
                onChange: { changes.value += 1 })
            model.selection = [payment.id]
            let deleted = await model.deleteSelected()
            #expect(!deleted && model.result == .failed && model.selection == [payment.id] && changes.value == 0)
            let stored = try await rig.repository.expense(id: payment.id)
            #expect(stored != nil)
        }
    }

    // MARK: Period

    @Test func aPeriodShowsItsCountThenDeletesExactlyThosePayments() async throws {
        try await withRig { rig, coordinator, changes in
            let hour: TimeInterval = 3_600
            _ = try await rig.repository.capture(CapturedPaymentInput(amount: "1.00"), at: epoch.addingTimeInterval(-1), defaultCurrency: .eur)
            _ = try await rig.repository.capture(CapturedPaymentInput(amount: "2.00"), at: epoch, defaultCurrency: .eur)
            _ = try await rig.repository.capture(CapturedPaymentInput(amount: "3.00"), at: epoch.addingTimeInterval(hour), defaultCurrency: .eur)
            let interval = DateInterval(start: epoch, end: epoch.addingTimeInterval(hour))
            let model = PeriodDeletionModel(coordinator: coordinator, onChange: { changes.value += 1 })
            await model.refreshCount(in: interval)
            #expect(model.count == 1)
            let deleted = await model.delete(in: interval)
            #expect(deleted && model.result == .deleted(1) && model.count == 0 && changes.value == 1)
            let remaining = try await rig.repository.query(ExpenseQuery())
            #expect(remaining.count == 2)
        }
    }

    @Test func aFailedPeriodDeletionReportsItAndChangesNothing() async throws {
        try await withRig { rig, _, changes in
            _ = try await rig.log()
            let model = PeriodDeletionModel(coordinator: failingCoordinator(rig), onChange: { changes.value += 1 })
            let interval = DateInterval(start: .distantPast, end: .distantFuture)
            await model.refreshCount(in: interval)
            #expect(model.count == nil)
            let deleted = await model.delete(in: interval)
            #expect(!deleted && model.result == .failed && changes.value == 0)
            let remaining = try await rig.repository.query(ExpenseQuery())
            #expect(remaining.count == 1)
        }
    }

    // MARK: Reset

    @Test func resetStaysDisabledUnlessTheTextIsExactlyRESET() async throws {
        try await withRig { rig, coordinator, _ in
            let model = ResetModel(coordinator: coordinator, cards: rig.dependencies.cards!)
            for text in ["", "r", "reset", "Reset", "RESE", "RESET ", " RESET", "RESETT", "RESET\n"] {
                model.typedText = text
                #expect(!model.canReset, "\(text.debugDescription)")
                let done = await model.reset()
                #expect(!done)
            }
            let stillThere = try await rig.repository.query(ExpenseQuery())
            #expect(stillThere.isEmpty)
            model.typedText = "RESET"
            #expect(model.canReset)
        }
    }

    @Test func theConfirmationStatesHowManyPaymentsAndCardsGo() async throws {
        try await withRig { rig, coordinator, _ in
            _ = try await rig.log(cardName: "UBB Visa")
            _ = try await rig.log(cardName: "Revolut")
            _ = try await rig.log(cardName: "Revolut")
            let model = ResetModel(coordinator: coordinator, cards: rig.dependencies.cards!)
            await model.loadCounts()
            #expect(model.confirmationMessage == "This permanently deletes 3 payments, 2 cards and every custom category.")
        }
    }

    @Test func resettingRemovesTheDataAndTellsTheApp() async throws {
        try await withRig { rig, coordinator, changes in
            _ = try await rig.log(cardName: "UBB Visa")
            let model = ResetModel(coordinator: coordinator, cards: rig.dependencies.cards!, onChange: { changes.value += 1 })
            model.typedText = "RESET"
            let done = await model.reset()
            #expect(done && model.result == .wasReset && model.typedText.isEmpty && changes.value == 1)
            let cards = try await rig.cards()
            #expect(cards.isEmpty)
            #expect(!model.canReset)
        }
    }

    @Test func aFailedResetChangesNothingAndReportsIt() async throws {
        try await withRig { rig, _, changes in
            _ = try await rig.log()
            let model = ResetModel(coordinator: failingCoordinator(rig), cards: rig.dependencies.cards!, onChange: { changes.value += 1 })
            model.typedText = "RESET"
            let done = await model.reset()
            #expect(!done && model.result == .failed && changes.value == 0 && model.typedText == "RESET")
            let remaining = try await rig.pending()
            #expect(remaining.count == 1)
        }
    }

    // MARK: Card deletion

    @Test func deletingACardStatesHowManyPaymentsLoseItAndRemovesIt() async throws {
        try await withRig { rig, coordinator, changes in
            let first = try await rig.log(cardName: "UBB Visa").expense
            _ = try await rig.log(cardName: "UBB Visa")
            let cardID = try #require(first.cardID)
            let model = CardDeletionModel(
                cardID: cardID, store: rig.dependencies.cards!, coordinator: coordinator, onChange: { changes.value += 1 })
            await model.loadCount()
            #expect(model.confirmationMessage
                == "Its 2 payments stay in your history as Unknown card. Its Wallet names and quick categories are removed.")
            let deleted = await model.delete()
            #expect(deleted && changes.value == 1)
            let cards = try await rig.cards()
            #expect(cards.isEmpty)
            let kept = try #require(try await rig.repository.expense(id: first.id))
            #expect(kept.cardID == nil)
        }
    }

    @Test func aFailedCardDeletionKeepsTheCardAndExplainsWhy() async throws {
        try await withRig { rig, _, changes in
            let payment = try await rig.log(cardName: "UBB Visa").expense
            let model = CardDeletionModel(
                cardID: try #require(payment.cardID), store: rig.dependencies.cards!, coordinator: failingCoordinator(rig),
                onChange: { changes.value += 1 })
            let deleted = await model.delete()
            #expect(!deleted && model.issue == .storageFailed && changes.value == 0)
            let cards = try await rig.cards()
            #expect(cards.count == 1)
        }
    }

    // MARK: Text

    @Test func everyCatalogKeyResolvesToRealText() {
        for key in DataText.catalogKeys {
            let value = Bundle.main.localizedString(forKey: key, value: "MISSING", table: nil)
            #expect(value != "MISSING" && value != key, "\(key)")
        }
    }

    @Test func countsAreWrittenInSingularAndPlural() {
        #expect(DataText.deleteTitle(1) == "Delete 1 payment?")
        #expect(DataText.deleteTitle(12) == "Delete 12 payments?")
        #expect(DataText.periodCount(0) == "0 payments in this period")
        #expect(DataText.deleted(1) == "Deleted 1 payment.")
        #expect(DataText.cards(1) == "1 card")
    }
}
