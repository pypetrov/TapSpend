import ExpenseCore
import Foundation
import PropertyBased
import Testing
@testable import TapSpend

private let epoch = Date(timeIntervalSince1970: 1_800_000_000)
private let hour: TimeInterval = 3_600

/// Requirements 25.3, 25.4 and 25.6 to 25.11 and 25.18: the destructive commands on a real store.
@MainActor
@Suite("Data management commands")
struct DataManagementTests {
    private func withFixture(_ body: (CategoryFixture) async throws -> Void) async throws {
        let fixture = try await CategoryFixture.make()
        defer { fixture.destroy() }
        try await body(fixture)
    }

    private func capture(_ fixture: CategoryFixture, merchant: String, card: String? = nil, at date: Date = epoch,
                         fileAs key: String? = nil) async throws -> ExpenseSnapshot {
        let expense = try await fixture.repository.capture(
            CapturedPaymentInput(amount: "5.00", merchant: merchant, cardName: card), at: date, defaultCurrency: .eur).expense
        if let key, let category = CategoryCatalog.category(forKey: key) {
            try await fixture.repository.assign(categoryID: category.id, to: expense.id, at: date)
        }
        return expense
    }

    // MARK: Payments

    @Test func deletingSelectedPaymentsRemovesExactlyThemAndReportsThePendingOnes() async throws {
        try await withFixture { f in
            let pending = try await capture(f, merchant: "A")
            let filed = try await capture(f, merchant: "B", fileAs: "food")
            let kept = try await capture(f, merchant: "C")
            let receipt = try await f.repository.deleteExpenses(ids: [pending.id, filed.id, UUID()])
            #expect(receipt.removedExpenseIDs == [pending.id, filed.id])
            #expect(receipt.removedPendingIDs == [pending.id])
            let remaining = try await f.repository.query(ExpenseQuery())
            #expect(remaining.map(\.id) == [kept.id])
        }
    }

    @Test func anEmptySelectionChangesNothing() async throws {
        try await withFixture { f in
            _ = try await capture(f, merchant: "A")
            let receipt = try await f.repository.deleteExpenses(ids: [])
            #expect(receipt == DestructiveReceipt())
            let remaining = try await f.repository.query(ExpenseQuery())
            #expect(remaining.count == 1)
        }
    }

    @Test func aPeriodIsCountedAndDeletedAsAHalfOpenInterval() async throws {
        try await withFixture { f in
            let interval = DateInterval(start: epoch, end: epoch.addingTimeInterval(hour))
            let before = try await capture(f, merchant: "Before", at: epoch.addingTimeInterval(-1))
            let atStart = try await capture(f, merchant: "Start", at: epoch)
            let inside = try await capture(f, merchant: "Inside", at: epoch.addingTimeInterval(hour / 2), fileAs: "food")
            let atEnd = try await capture(f, merchant: "End", at: epoch.addingTimeInterval(hour))
            let count = try await f.repository.countExpenses(in: interval)
            #expect(count == 2)
            let receipt = try await f.repository.deleteExpenses(in: interval)
            #expect(receipt.removedExpenseIDs == [atStart.id, inside.id])
            #expect(receipt.removedPendingIDs == [atStart.id])
            let remaining = Set(try await f.repository.query(ExpenseQuery()).map(\.id))
            #expect(remaining == [before.id, atEnd.id])
        }
    }

    // MARK: Cards

    @Test func deletingACardKeepsItsPaymentsWithoutACardAndRemovesItsNamesAndQuickSet() async throws {
        try await withFixture { f in
            let payment = try await capture(f, merchant: "A", card: "UBB Visa")
            let other = try await capture(f, merchant: "B", card: "Revolut")
            let cardID = try #require(payment.cardID)
            let food = try #require(CategoryCatalog.category(forKey: "food")).id
            try await f.repository.applyQuickSet(.add(categoryID: food, to: .card(cardID)))
            let receipt = try await f.repository.deleteCard(id: cardID, at: epoch)
            #expect(receipt.removedCardIDs == [cardID] && receipt.removedExpenseIDs.isEmpty)
            let stored = try #require(try await f.repository.expense(id: payment.id))
            #expect(stored.cardID == nil)
            let cards = try await f.repository.cards()
            #expect(cards.map(\.id) == [other.cardID])
            let quickSets = try await f.repository.quickSets()
            #expect(quickSets.cardCategoryIDs[cardID] == nil)
            // A later payment with the same Wallet name creates a new card.
            let again = try await capture(f, merchant: "C", card: "ubb visa")
            #expect(again.cardID != nil && again.cardID != cardID)
        }
    }

    @Test func deletingAMissingCardThrowsAndChangesNothing() async throws {
        try await withFixture { f in
            _ = try await capture(f, merchant: "A", card: "UBB Visa")
            await #expect(throws: RepositoryError.notFound) { try await f.repository.deleteCard(id: UUID(), at: epoch) }
            let cards = try await f.repository.cards()
            #expect(cards.count == 1)
        }
    }

    // MARK: Reset

    @Test func resetRemovesEveryUserRecordAndRestoresTheSeededCatalogAndQuickSet() async throws {
        try await withFixture { f in
            _ = try await capture(f, merchant: "A", card: "UBB Visa", fileAs: "food")
            _ = try await capture(f, merchant: "B")
            let custom = try await f.repository.addCategory(name: "Reset custom", symbolName: "star", colorToken: "red")
            let food = try #require(CategoryCatalog.category(forKey: "food"))
            try await f.repository.renameCategory(id: food.id, to: "Renamed food")
            try await f.repository.restyleCategory(id: food.id, symbolName: "star", colorToken: "red")
            let coffee = try #require(CategoryCatalog.category(forKey: "coffee")).id
            try await f.repository.applyQuickSet(.add(categoryID: custom.id, to: .defaultSet))
            try await f.repository.archiveCategory(id: coffee)
            let before = f.preferences.defaultCurrency
            f.preferences.defaultCurrency = .usd

            let receipt = try await f.repository.resetAllData(at: epoch)
            #expect(receipt.isReset && receipt.removedExpenseCount == 2 && receipt.removedPendingIDs.count == 1)
            #expect(receipt.removedCardIDs.count == 1 && receipt.removedCategoryIDs == [custom.id])

            let expenses = try await f.repository.query(ExpenseQuery())
            let cards = try await f.repository.cards()
            #expect(expenses.isEmpty && cards.isEmpty)
            let categories = try await f.repository.categories()
            let storedIDs = Set(categories.map(\.id))
            let builtInIDs = Set(CategoryCatalog.builtIn.map(\.id))
            #expect(storedIDs == builtInIDs && categories.count == builtInIDs.count)
            for original in CategoryCatalog.builtIn {
                let restored = try #require(categories.first { $0.id == original.id })
                #expect(restored.name == original.name && restored.symbolName == original.symbolName)
                #expect(restored.colorToken == original.colorToken && restored.isActive)
            }
            let quickSets = try await f.repository.quickSets()
            #expect(quickSets.defaultCategoryIDs == CategoryCatalog.suggestedDefaultCategoryIDs)
            #expect(quickSets.cardCategoryIDs.isEmpty)
            // Preferences are not part of the store and stay as they were (25.11).
            #expect(f.preferences.defaultCurrency == .usd && before != .usd)
        }
    }

    @Test func resetKeepsTheLastCaptureTimeAndItsEmptyFlag() async throws {
        try await withFixture { f in
            _ = try await f.repository.capture(CapturedPaymentInput(), at: epoch, defaultCurrency: .eur)
            let setup = f.preferences.automationSetup
            #expect(setup.lastCaptureWasEmpty)
            _ = try await f.repository.resetAllData(at: epoch)
            #expect(f.preferences.automationSetup == setup)
        }
    }
}

/// Feature: apple-pay-expense-tracker, Property 26: Bulk deletion removes exactly the chosen payments.
/// Validates: Requirements 25.3, 25.4, 25.14.
@Suite("Property 26: bulk deletion removes exactly the chosen payments")
struct BulkDeletionPropertyTests {
    /// Seconds from the interval start, on and around both boundaries.
    private static let offsets: [TimeInterval] = [-hour, -1, 0, 1, hour / 2, hour - 1, hour, hour + 1, 2 * hour]
    private static let interval = DateInterval(start: epoch, end: epoch.addingTimeInterval(hour))

    private struct Plan: Sendable {
        let offsetIndexes: [Int]
        let filedMask: Int
        let selectionMask: Int
    }

    private static let plans = zip(Gen.int(in: 0...(offsets.count - 1)).array(of: 0...10), Gen.int(in: 0...2047), Gen.int(in: 0...2047))
        .map { Plan(offsetIndexes: $0.0, filedMask: $0.1, selectionMask: $0.2) }

    /// Stores the plan's payments (some filed), returns them in order.
    private static func store(_ plan: Plan, in repository: CoreDataRepository) async throws -> [ExpenseSnapshot] {
        let food = CategoryCatalog.category(forKey: "food")!.id
        var stored: [ExpenseSnapshot] = []
        for (position, index) in plan.offsetIndexes.enumerated() {
            let date = epoch.addingTimeInterval(offsets[index])
            let created = try await repository.capture(
                CapturedPaymentInput(amount: "\(position + 1).00", merchant: "Shop \(position)", cardName: position % 2 == 0 ? "UBB" : nil),
                at: date, defaultCurrency: .eur).expense
            if plan.filedMask >> position & 1 == 1 {
                try await repository.assign(categoryID: food, to: created.id, at: date)
            }
            stored.append(try #require(try await repository.expense(id: created.id)))
        }
        return stored
    }

    private static func check(removed: Set<UUID>, receipt: DestructiveReceipt, before: [ExpenseSnapshot],
                              repository: CoreDataRepository) async throws {
        let after = try await repository.query(ExpenseQuery())
        let survivors = before.filter { !removed.contains($0.id) }
        #expect(Set(after.map(\.id)) == Set(survivors.map(\.id)))
        for survivor in survivors {
            let current = after.first { $0.id == survivor.id }
            #expect(current == survivor)
        }
        #expect(receipt.removedExpenseIDs == removed)
        #expect(receipt.removedPendingIDs == Set(before.filter { removed.contains($0.id) && $0.isPending }.map(\.id)))
    }

    @Test func deletingASelectionOrAPeriodRemovesExactlyTheMatchingPayments() async throws {
        let preferences = TestStore.isolatedPreferences()
        let controller = try await TestStore.make(preferences: preferences)
        defer { TestStore.destroy(controller) }
        let repository = CoreDataRepository(controller: controller, preferences: preferences)
        await propertyCheck(count: 100, input: Self.plans) { plan in
            do {
                // Selection.
                var before = try await Self.store(plan, in: repository)
                let selected = Set(before.enumerated().filter { plan.selectionMask >> $0.offset & 1 == 1 }.map(\.element.id))
                let byIDs = try await repository.deleteExpenses(ids: selected)
                try await Self.check(removed: selected, receipt: byIDs, before: before, repository: repository)
                // Period, over what is left plus fresh payments.
                _ = try await repository.resetAllData(at: epoch)
                before = try await Self.store(plan, in: repository)
                let inside = Set(before.filter { Self.interval.start <= $0.paymentDate && $0.paymentDate < Self.interval.end }.map(\.id))
                let counted = try await repository.countExpenses(in: Self.interval)
                #expect(counted == inside.count)
                let byPeriod = try await repository.deleteExpenses(in: Self.interval)
                try await Self.check(removed: inside, receipt: byPeriod, before: before, repository: repository)
                _ = try await repository.resetAllData(at: epoch)
            } catch {
                Issue.record("unexpected error: \(error)")
            }
        }
    }
}
