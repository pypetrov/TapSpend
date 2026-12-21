import CoreData
import ExpenseCore
import Foundation
import Testing
@testable import TapSpend

private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
private func at(_ seconds: Double) -> Date { t0.addingTimeInterval(seconds) }
private func eur(_ text: String) -> Money { Money(amount: Decimal(string: text, locale: Locale(identifier: "en_US_POSIX"))!, currency: .eur) }
private let groceries = CategoryCatalog.category(forKey: "groceries")!.id
private let food = CategoryCatalog.category(forKey: "food")!.id
private let tech = CategoryCatalog.category(forKey: "tech")!.id

/// A repository on a fresh store, with its own preferences.
private struct Fixture {
    let controller: PersistenceController
    let repository: CoreDataRepository
    let preferences: AppPreferences

    static func make() async throws -> Fixture {
        let preferences = TestStore.isolatedPreferences()
        let controller = try await TestStore.make(preferences: preferences)
        return Fixture(controller: controller, repository: CoreDataRepository(controller: controller, preferences: preferences), preferences: preferences)
    }

    func destroy() { TestStore.destroy(controller) }

    func capture(_ amount: String? = "10.00", merchant: String? = "Lidl", card: String? = "UBB Visa", at date: Date = t0) async throws -> CaptureReceipt {
        try await repository.capture(CapturedPaymentInput(amount: amount, merchant: merchant, cardName: card), at: date, defaultCurrency: .eur)
    }

    func draft(_ amount: String? = "5.00", category: UUID? = groceries, merchant: String? = "Billa", date: Date = at(100)) -> ExpenseDraft {
        ExpenseDraft(money: amount.map(eur), merchant: merchant, categoryID: category, paymentDate: date)
    }
}

@Suite("Capture")
struct CaptureTests {
    @Test func storesAPendingAutomatedExpenseWithAmountMerchantAndCard() async throws {
        let f = try await Fixture.make(); defer { f.destroy() }
        let receipt = try await f.capture("12,50 €", merchant: "  Lidl ", card: "UBB Visa")
        let expense = receipt.expense
        #expect(expense.money == eur("12.5"))
        #expect(expense.merchant == "Lidl")
        #expect(expense.normalizedMerchant == "lidl")
        #expect(expense.source == .automated)
        #expect(expense.paymentDate == t0)
        #expect(expense.isPending)
        #expect(expense.rawAmountText == nil)
        #expect(receipt.registeredNewCard)
        #expect(expense.cardID != nil)
    }

    @Test func theStoredExpenseEqualsTheReceipt() async throws {
        let f = try await Fixture.make(); defer { f.destroy() }
        let receipt = try await f.capture()
        #expect(try await f.repository.expense(id: receipt.expense.id) == receipt.expense)
        #expect(try await f.repository.pending() == [receipt.expense])
    }

    @Test func isDurableByTheTimeItReturns() async throws {
        let f = try await Fixture.make(); defer { f.destroy() }
        let receipt = try await f.capture()
        // A brand-new repository over the same store sees it.
        let other = CoreDataRepository(controller: f.controller, preferences: f.preferences)
        #expect(try await other.expense(id: receipt.expense.id) != nil)
    }

    @Test func anUnreadableAmountIsKeptAsRawText() async throws {
        let f = try await Fixture.make(); defer { f.destroy() }
        let expense = try await f.capture("twelve euros").expense
        #expect(expense.money == nil)
        #expect(expense.rawAmountText == "twelve euros")
    }

    @Test func missingFieldsAreStoredAsNothing() async throws {
        let f = try await Fixture.make(); defer { f.destroy() }
        let expense = try await f.capture(nil, merchant: nil, card: nil).expense
        #expect(expense.money == nil && expense.rawAmountText == nil && expense.merchant == nil && expense.cardID == nil)
        let blank = try await f.capture("  ", merchant: "   ", card: "").expense
        #expect(blank.money == nil && blank.rawAmountText == nil && blank.merchant == nil && blank.cardID == nil)
        #expect(try await f.repository.cards().isEmpty)
    }

    @Test func theDefaultCurrencyAppliesWhenTheTextHasNone() async throws {
        let f = try await Fixture.make(); defer { f.destroy() }
        let usd = try await f.repository.capture(CapturedPaymentInput(amount: "12.50"), at: t0, defaultCurrency: .usd).expense
        #expect(usd.money?.currency == .usd)
        let gbp = try await f.repository.capture(CapturedPaymentInput(amount: "£12.50"), at: t0, defaultCurrency: .usd).expense
        #expect(gbp.money?.currency == .gbp)
    }

    @Test func matchingCardsAreLinkedNotDuplicated() async throws {
        let f = try await Fixture.make(); defer { f.destroy() }
        let first = try await f.capture(card: "UBB Visa").expense
        let second = try await f.capture(card: "  ubb   VISA ", at: at(500))
        #expect(second.expense.cardID == first.cardID)
        #expect(!second.registeredNewCard)
        #expect(try await f.repository.cards().count == 1)
        let other = try await f.capture(card: "Revolut", at: at(900)).expense
        #expect(other.cardID != first.cardID)
        #expect(try await f.repository.cards().count == 2)
    }

    @Test func aRepeatWithinAMinuteIsFlaggedButStillStored() async throws {
        let f = try await Fixture.make(); defer { f.destroy() }
        let first = try await f.capture(at: t0).expense
        let repeated = try await f.capture(at: at(30)).expense
        let late = try await f.capture(at: at(30 + 61)).expense
        let different = try await f.capture("11.00", at: at(120)).expense
        #expect(!first.isPossibleDuplicate)
        #expect(repeated.isPossibleDuplicate)
        #expect(!late.isPossibleDuplicate)
        #expect(!different.isPossibleDuplicate)
        #expect(try await f.repository.pending().count == 4)
    }

    @Test func recordsWhenTheAutomationLastRan() async throws {
        let f = try await Fixture.make(); defer { f.destroy() }
        #expect(f.preferences.lastAutomatedCapture == nil)
        _ = try await f.capture(at: at(42))
        #expect(f.preferences.lastAutomatedCapture == at(42))
    }
    @Test func theReceiptClassifiesTheCaptureAndTheFlagIsWrittenWithTheTime() async throws {
        let f = try await Fixture.make(); defer { f.destroy() }
        #expect(!f.preferences.automationSetup.lastCaptureWasEmpty)
        let empty = try await f.capture(nil, merchant: " ", card: "\u{00A0}", at: at(10))
        #expect(empty.completeness == .empty)
        #expect(f.preferences.automationSetup == AutomationSetupState(lastCapture: at(10), lastCaptureWasEmpty: true))
        let partial = try await f.capture(nil, merchant: "Lidl", card: nil, at: at(20))
        #expect(partial.completeness == .partial)
        #expect(f.preferences.automationSetup == AutomationSetupState(lastCapture: at(20), lastCaptureWasEmpty: false))
        let complete = try await f.capture(at: at(30))
        #expect(complete.completeness == .complete)
    }
}

@Suite("Manual entry and editing")
struct ManualEntryTests {
    @Test func savesAFiledManualExpense() async throws {
        let f = try await Fixture.make(); defer { f.destroy() }
        let saved = try await f.repository.saveManual(f.draft(), at: at(200))
        #expect(saved.source == .manual)
        #expect(!saved.isPending)
        #expect(saved.categorizedAt == at(200))
        #expect(saved.createdAt == at(200) && saved.modifiedAt == at(200))
        #expect(saved.paymentDate == at(100))
        #expect(try await f.repository.expense(id: saved.id) == saved)
    }

    @Test func rejectsAMissingOrNonPositiveAmount() async throws {
        let f = try await Fixture.make(); defer { f.destroy() }
        await #expect(throws: RepositoryError.invalidAmount) { try await f.repository.saveManual(f.draft(nil), at: t0) }
        await #expect(throws: RepositoryError.invalidAmount) { try await f.repository.saveManual(f.draft("0"), at: t0) }
        await #expect(throws: RepositoryError.invalidAmount) { try await f.repository.saveManual(f.draft("-3"), at: t0) }
        #expect(try await f.repository.query(ExpenseQuery()).isEmpty)
    }

    @Test func requiresAnActiveCategory() async throws {
        let f = try await Fixture.make(); defer { f.destroy() }
        await #expect(throws: RepositoryError.categoryRequired) { try await f.repository.saveManual(f.draft(category: nil), at: t0) }
        await #expect(throws: RepositoryError.categoryNotActive) { try await f.repository.saveManual(f.draft(category: UUID()), at: t0) }
        try await f.repository.archiveCategory(id: tech)
        await #expect(throws: RepositoryError.categoryNotActive) { try await f.repository.saveManual(f.draft(category: tech), at: t0) }
        #expect(try await f.repository.query(ExpenseQuery()).isEmpty)
    }

    @Test func editingUpdatesFieldsAndTheModificationTime() async throws {
        let f = try await Fixture.make(); defer { f.destroy() }
        let saved = try await f.repository.saveManual(f.draft(), at: at(200))
        var edit = f.draft("7.25", category: food, merchant: "Shell", date: at(150))
        edit.id = saved.id
        edit.note = "  fuel for the trip "
        let updated = try await f.repository.update(edit, at: at(300))
        #expect(updated.money == eur("7.25"))
        #expect(updated.merchant == "Shell" && updated.normalizedMerchant == "shell")
        #expect(updated.note == "fuel for the trip")
        #expect(updated.categoryID == food && updated.categorizedAt == at(300))
        #expect(updated.paymentDate == at(150))
        #expect(updated.modifiedAt == at(300) && updated.createdAt == at(200))
        #expect(try await f.repository.expense(id: saved.id) == updated)

        // Changing something other than the category does not move the categorisation time.
        edit.note = "different"
        let again = try await f.repository.update(edit, at: at(400))
        #expect(again.categorizedAt == at(300) && again.modifiedAt == at(400))
    }

    @Test func editingValidatesLikeCreating() async throws {
        let f = try await Fixture.make(); defer { f.destroy() }
        let saved = try await f.repository.saveManual(f.draft(), at: at(200))
        var edit = f.draft("0"); edit.id = saved.id
        await #expect(throws: RepositoryError.invalidAmount) { try await f.repository.update(edit, at: at(300)) }
        edit = f.draft("5", category: nil); edit.id = saved.id
        await #expect(throws: RepositoryError.categoryRequired) { try await f.repository.update(edit, at: at(300)) }
        var unknown = f.draft(); unknown.id = UUID()
        await #expect(throws: RepositoryError.notFound) { try await f.repository.update(unknown, at: at(300)) }
        #expect(try await f.repository.expense(id: saved.id) == saved)    // nothing changed
    }

    @Test func anAutomatedPaymentCanBeCompletedWithoutBeingFiled() async throws {
        let f = try await Fixture.make(); defer { f.destroy() }
        let captured = try await f.capture("garbled").expense
        var edit = ExpenseDraft(id: captured.id, money: eur("9.99"), merchant: "Lidl", paymentDate: t0)
        edit.cardID = captured.cardID
        let updated = try await f.repository.update(edit, at: at(60))
        #expect(updated.money == eur("9.99"))
        #expect(updated.rawAmountText == nil)
        #expect(updated.isPending)
    }

    @Test func deletingRemovesTheExpense() async throws {
        let f = try await Fixture.make(); defer { f.destroy() }
        let saved = try await f.repository.saveManual(f.draft(), at: t0)
        try await f.repository.delete(id: saved.id)
        #expect(try await f.repository.expense(id: saved.id) == nil)
        await #expect(throws: RepositoryError.notFound) { try await f.repository.delete(id: saved.id) }
    }
}

@Suite("Categorising, queries and recovery")
struct CategorisingTests {
    @Test func assigningFilesAPendingPayment() async throws {
        let f = try await Fixture.make(); defer { f.destroy() }
        let pending = try await f.capture().expense
        try await f.repository.assign(categoryID: food, to: pending.id, at: at(90))
        let filed = try #require(try await f.repository.expense(id: pending.id))
        #expect(filed.categoryID == food && filed.categorizedAt == at(90) && filed.modifiedAt == at(90))
        #expect(!filed.isPending)
        #expect(try await f.repository.pending().isEmpty)
    }

    @Test func assigningRejectsUnknownArchivedAndMissingTargets() async throws {
        let f = try await Fixture.make(); defer { f.destroy() }
        let pending = try await f.capture().expense
        await #expect(throws: RepositoryError.categoryNotActive) { try await f.repository.assign(categoryID: UUID(), to: pending.id, at: t0) }
        try await f.repository.archiveCategory(id: tech)
        await #expect(throws: RepositoryError.categoryNotActive) { try await f.repository.assign(categoryID: tech, to: pending.id, at: t0) }
        await #expect(throws: RepositoryError.notFound) { try await f.repository.assign(categoryID: food, to: UUID(), at: t0) }
        #expect(try await f.repository.expense(id: pending.id)?.isPending == true)
    }

    @Test func pendingPaymentsAreOldestFirst() async throws {
        let f = try await Fixture.make(); defer { f.destroy() }
        let newest = try await f.capture("3.00", at: at(300)).expense
        let oldest = try await f.capture("1.00", at: at(100)).expense
        let middle = try await f.capture("2.00", at: at(200)).expense
        #expect(try await f.repository.pending().map(\.id) == [oldest.id, middle.id, newest.id])
    }

    @Test func queriesFilterByPeriodCardCategoryAndPending() async throws {
        let f = try await Fixture.make(); defer { f.destroy() }
        let a = try await f.capture("1.00", card: "UBB", at: at(100)).expense
        let b = try await f.capture("2.00", card: "Revolut", at: at(200)).expense
        let c = try await f.capture("3.00", card: "UBB", at: at(300)).expense
        try await f.repository.assign(categoryID: food, to: c.id, at: at(310))

        func ids(_ q: ExpenseQuery) async throws -> [UUID] { try await f.repository.query(q).map(\.id) }
        #expect(try await ids(ExpenseQuery()) == [c.id, b.id, a.id])                                         // newest first
        #expect(try await ids(ExpenseQuery(interval: DateInterval(start: at(100), end: at(300)))) == [b.id, a.id])   // end excluded
        #expect(try await ids(ExpenseQuery(cardID: a.cardID)) == [c.id, a.id])
        #expect(try await ids(ExpenseQuery(categoryID: food)) == [c.id])
        #expect(try await ids(ExpenseQuery(pendingOnly: true)) == [b.id, a.id])
        #expect(try await ids(ExpenseQuery(interval: DateInterval(start: at(100), end: at(301)), cardID: a.cardID, categoryID: food)) == [c.id])
    }

    @Test func discardingThenRestoringBringsBackEveryValue() async throws {
        let f = try await Fixture.make(); defer { f.destroy() }
        let captured = try await f.capture("12.50", merchant: "Lidl", card: "UBB").expense
        let snapshot = try await f.repository.discard(id: captured.id)
        #expect(snapshot == captured)
        #expect(try await f.repository.expense(id: captured.id) == nil)
        try await f.repository.restore(snapshot)
        #expect(try await f.repository.expense(id: captured.id) == captured)
    }

    @Test func restoringRefusesAnIdentifierThatAlreadyExists() async throws {
        let f = try await Fixture.make(); defer { f.destroy() }
        let captured = try await f.capture().expense
        await #expect(throws: RepositoryError.alreadyExists) { try await f.repository.restore(captured) }
        await #expect(throws: RepositoryError.notFound) { try await f.repository.discard(id: UUID()) }
        #expect(try await f.repository.query(ExpenseQuery()).count == 1)
    }

    @Test(.timeLimit(.minutes(1)))
    func saveNotificationsReachObservers() async throws {
        let f = try await Fixture.make(); defer { f.destroy() }
        var iterator = f.repository.changes().makeAsyncIterator()
        _ = try await f.repository.saveManual(f.draft(), at: t0)
        let event: Void? = await iterator.next()
        #expect(event != nil)
    }

    @Test func theViewContextSeesNewExpensesWithoutARestart() async throws {
        let f = try await Fixture.make(); defer { f.destroy() }
        let context = f.controller.viewContext
        func visibleCount() async throws -> Int {
            try await context.perform { try StoreFetch.count(PersistenceModel.Entity.expense, in: context) }
        }
        #expect(try await visibleCount() == 0)
        _ = try await f.capture()
        var seen = 0
        for _ in 0..<60 where seen == 0 {                    // the merge arrives asynchronously
            seen = try await visibleCount()
            if seen == 0 { try await Task.sleep(for: .milliseconds(50)) }
        }
        #expect(seen == 1)
    }
}

@Suite("Categories, cards and quick sets")
struct CatalogRepositoryTests {
    @Test func categoriesCanBeAddedRenamedRestyledArchivedAndRestored() async throws {
        let f = try await Fixture.make(); defer { f.destroy() }
        #expect(try await f.repository.categories().count == 22)
        let cinema = try await f.repository.addCategory(name: "  Cinema ", symbolName: "film", colorToken: "red")
        #expect(cinema.name == "Cinema" && cinema.isActive)
        try await f.repository.renameCategory(id: cinema.id, to: "Movies")
        try await f.repository.restyleCategory(id: cinema.id, symbolName: "popcorn", colorToken: "orange")
        var stored = try #require(try await f.repository.categories().first { $0.id == cinema.id })
        #expect(stored.name == "Movies" && stored.symbolName == "popcorn" && stored.colorToken == "orange")

        try await f.repository.archiveCategory(id: cinema.id)
        stored = try #require(try await f.repository.categories().first { $0.id == cinema.id })
        #expect(stored.isArchived)
        try await f.repository.restoreCategory(id: cinema.id)
        #expect(try await f.repository.categories().first { $0.id == cinema.id }?.isActive == true)
    }

    @Test func categoryNameRulesAreEnforced() async throws {
        let f = try await Fixture.make(); defer { f.destroy() }
        await #expect(throws: RepositoryError.category(.invalidName(.duplicate))) {
            try await f.repository.addCategory(name: "groceries", symbolName: "x", colorToken: "x")
        }
        await #expect(throws: RepositoryError.category(.invalidName(.empty))) {
            try await f.repository.addCategory(name: "   ", symbolName: "x", colorToken: "x")
        }
        await #expect(throws: RepositoryError.category(.invalidName(.tooLong(maximum: 30)))) {
            try await f.repository.addCategory(name: String(repeating: "a", count: 31), symbolName: "x", colorToken: "x")
        }
        await #expect(throws: RepositoryError.category(.unknownCategory)) { try await f.repository.renameCategory(id: UUID(), to: "Anything") }
        #expect(try await f.repository.categories().count == 22)
    }

    @Test func archivingKeepsTheCategoryOnExpensesButLeavesQuickSets() async throws {
        let f = try await Fixture.make(); defer { f.destroy() }
        let filed = try await f.repository.saveManual(f.draft(category: groceries), at: t0)
        try await f.repository.archiveCategory(id: groceries)
        #expect(try await f.repository.expense(id: filed.id)?.categoryID == groceries)
        let quick = try await f.repository.quickSets()
        #expect(!quick.defaultCategoryIDs.contains(groceries))
        #expect(quick.defaultCategoryIDs.count == 4)
    }

    @Test func theOnlyDefaultQuickCategoryCannotBeArchived() async throws {
        let f = try await Fixture.make(); defer { f.destroy() }
        for id in CategoryCatalog.suggestedDefaultCategoryIDs.dropFirst() {
            try await f.repository.applyQuickSet(.remove(categoryID: id, from: .defaultSet))
        }
        #expect(try await f.repository.quickSets().defaultCategoryIDs == [groceries])
        await #expect(throws: RepositoryError.quickSet(.cannotArchiveOnlyDefaultCategory)) { try await f.repository.archiveCategory(id: groceries) }
        #expect(try await f.repository.categories().first { $0.id == groceries }?.isActive == true)
        #expect(try await f.repository.quickSets().defaultCategoryIDs == [groceries])
    }

    @Test func cardsRegisterRenameAndKeepMatching() async throws {
        let f = try await Fixture.make(); defer { f.destroy() }
        let dsk = try await f.repository.addCard(walletName: "DSK Visa", displayName: "DSK", colorToken: "green")
        await #expect(throws: RepositoryError.card(.duplicateWalletName(existing: dsk.id))) {
            try await f.repository.addCard(walletName: " dsk  VISA ")
        }
        try await f.repository.renameCard(id: dsk.id, displayName: "My DSK")
        try await f.repository.recolorCard(id: dsk.id, colorToken: "purple")

        let captured = try await f.capture(card: "dsk visa").expense
        #expect(captured.cardID == dsk.id)
        let stored = try #require(try await f.repository.cards().first)
        #expect(stored.displayName == "My DSK" && stored.walletName == "DSK Visa" && stored.colorToken == "purple")
        #expect(try await f.repository.cards().count == 1)
    }

    @Test func quickSetCommandsPersistInOrderAndEnforceTheLimits() async throws {
        let f = try await Fixture.make(); defer { f.destroy() }
        let defaults = CategoryCatalog.suggestedDefaultCategoryIDs
        let cinema = try await f.repository.addCategory(name: "Cinema", symbolName: "film", colorToken: "red")
        let coffee = try #require(CategoryCatalog.category(forKey: "coffee")).id

        try await f.repository.applyQuickSet(.add(categoryID: cinema.id, to: .defaultSet))
        try await f.repository.applyQuickSet(.add(categoryID: coffee, to: .defaultSet))
        #expect(try await f.repository.quickSets().defaultCategoryIDs == defaults + [cinema.id, coffee])

        await #expect(throws: RepositoryError.quickSet(.atMostSeven)) {
            try await f.repository.applyQuickSet(.add(categoryID: tech, to: .defaultSet))
        }
        let reversed = Array((defaults + [cinema.id, coffee]).reversed())
        try await f.repository.applyQuickSet(.reorder(.defaultSet, to: reversed))
        #expect(try await f.repository.quickSets().defaultCategoryIDs == reversed)
    }

    @Test func cardOverridesAreCreatedUsedAndReset() async throws {
        let f = try await Fixture.make(); defer { f.destroy() }
        let card = try await f.repository.addCard(walletName: "Revolut")
        try await f.repository.applyQuickSet(.add(categoryID: tech, to: .card(card.id)))
        try await f.repository.applyQuickSet(.add(categoryID: food, to: .card(card.id)))
        var state = try await f.repository.quickSets()
        #expect(state.cardCategoryIDs[card.id] == [tech, food])
        #expect(QuickSetPolicy().categories(for: card.id, in: state) == [tech, food])
        #expect(state.defaultCategoryIDs.count == 5)

        // Archiving the override's only remaining category deletes the override.
        try await f.repository.applyQuickSet(.remove(categoryID: food, from: .card(card.id)))
        try await f.repository.archiveCategory(id: tech)
        state = try await f.repository.quickSets()
        #expect(state.cardCategoryIDs[card.id] == nil)

        try await f.repository.applyQuickSet(.add(categoryID: food, to: .card(card.id)))
        try await f.repository.applyQuickSet(.reset(cardID: card.id))
        #expect(try await f.repository.quickSets().cardCategoryIDs.isEmpty)
    }

    @Test func aRejectedQuickSetCommandChangesNothing() async throws {
        let f = try await Fixture.make(); defer { f.destroy() }
        let before = try await f.repository.quickSets()
        await #expect(throws: RepositoryError.quickSet(.alreadyInSet)) {
            try await f.repository.applyQuickSet(.add(categoryID: groceries, to: .defaultSet))
        }
        await #expect(throws: RepositoryError.quickSet(.categoryNotActive)) {
            try await f.repository.applyQuickSet(.add(categoryID: UUID(), to: .defaultSet))
        }
        #expect(try await f.repository.quickSets() == before)
    }
}

@Suite("Store failures and reopening")
struct StoreFailureTests {
    @Test func aCommandThatFailsToSaveLeavesTheStoreUsable() async throws {
        let f = try await Fixture.make(); defer { f.destroy() }
        let saved = try await f.capture().expense
        // An expense record without its required fields cannot be saved.
        await #expect(throws: (any Error).self) {
            try await f.repository.run { context in
                _ = NSEntityDescription.insertNewObject(forEntityName: "ExpenseRecord", into: context)
            }
        }
        // A command that throws midway saves nothing, including its earlier writes.
        await #expect(throws: RepositoryError.notFound) {
            try await f.repository.run { context in
                let record = NSEntityDescription.insertNewObject(forEntityName: "ExpenseRecord", into: context)
                RecordMapping.write(ExpenseSnapshot(paymentDate: t0), to: record)
                throw RepositoryError.notFound
            }
        }
        #expect(try await f.repository.query(ExpenseQuery()).map(\.id) == [saved.id])
        // And the next command works normally.
        _ = try await f.capture("3.00", at: at(120))
        #expect(try await f.repository.query(ExpenseQuery()).count == 2)
    }

    @Test func dataSurvivesClosingAndReopeningTheStore() async throws {
        let preferences = TestStore.isolatedPreferences()
        let first = try await TestStore.make(preferences: preferences)
        defer { TestStore.destroy(first) }
        let repository = CoreDataRepository(controller: first, preferences: preferences)
        let receipt = try await repository.capture(
            CapturedPaymentInput(amount: "12.34", merchant: "Lidl", cardName: "UBB Visa"), at: t0, defaultCurrency: .eur)
        try await repository.archiveCategory(id: tech)

        let second = PersistenceController(storeURL: first.storeURL)
        try await second.load(preferences: preferences, now: at(60))
        let reopened = CoreDataRepository(controller: second, preferences: preferences)
        #expect(try await reopened.expense(id: receipt.expense.id) == receipt.expense)
        #expect(try await reopened.categories().first { $0.id == tech }?.isArchived == true)
        // Opening again does not reseed or duplicate anything.
        #expect(try await reopened.categories().count == CategoryCatalog.builtIn.count)
    }
}
