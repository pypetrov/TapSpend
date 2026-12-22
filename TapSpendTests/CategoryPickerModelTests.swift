import ExpenseCore
import Foundation
import Testing
@testable import TapSpend

/// Requirements 4.1 to 4.3 and 10.1 to 10.3, 10.7 to 10.9, 10.15 and 10.16 through the picker's
/// view model, on a real store with the notifying repository the app uses.
@MainActor
@Suite("Category picker model")
struct CategoryPickerModelTests {
    private static let locale = Locale(identifier: "en_US")
    private static let chosenAt = Date(timeIntervalSince1970: 1_900_000_000)

    private func id(_ key: String) -> UUID { CategoryCatalog.category(forKey: key)!.id }

    private func withRig(_ body: (CaptureRig) async throws -> Void) async throws {
        let rig = try await CaptureRig.make()
        defer { rig.destroy() }
        try await body(rig)
    }

    private func store(_ rig: CaptureRig) -> LiveCategoryPickerStore {
        LiveCategoryPickerStore(expenses: rig.dependencies.repository, catalog: rig.dependencies.quickSets!)
    }

    /// A model that has loaded `payment`, with a fixed clock and locale.
    private func loadedModel(_ rig: CaptureRig, _ payment: ExpenseSnapshot) async -> CategoryPickerModel {
        let chosenAt = Self.chosenAt
        let model = CategoryPickerModel(
            expenseID: payment.id, store: store(rig), now: { chosenAt },
            formatter: MoneyFormatter(locale: Self.locale)
        )
        await model.retry()
        return model
    }

    private func tileIDs(_ model: CategoryPickerModel) -> [UUID] { model.content?.tiles.map(\.id) ?? [] }

    // MARK: - Header

    @Test func projectsTheFormattedAmountMerchantAndCard() async throws {
        try await withRig { rig in
            let payment = try await rig.log(amount: "12.50", merchant: "Lidl", cardName: "UBB Visa").expense
            let model = await loadedModel(rig, payment)
            let content = try #require(model.content)
            let money = try #require(payment.money)
            #expect(content.amount == .formatted(MoneyFormatter(locale: Self.locale).string(for: money)))
            #expect(content.merchant == .named("Lidl"))
            guard case .linked(let card) = content.card else { Issue.record("expected a linked card"); return }
            #expect(card.walletName == "UBB Visa")
            #expect(!content.needsAmount && !content.isPossibleDuplicate)
        }
    }

    @Test func aPaymentWithoutAnAmountOrCardOffersBothControls() async throws {
        try await withRig { rig in
            let cards = try await rig.dependencies.quickSets!.cards()
            let payment = try await rig.log(amount: nil, merchant: nil, cardName: nil).expense
            let model = await loadedModel(rig, payment)
            let content = try #require(model.content)
            #expect(content.amount == .needsReview && content.needsAmount)
            #expect(content.merchant == .unknown)
            #expect(content.card == .missing(choices: cards))
        }
    }

    @Test func aSecondIdenticalCaptureIsFlaggedAsADuplicate() async throws {
        try await withRig { rig in
            _ = try await rig.log()
            let second = try await rig.log()
            let model = await loadedModel(rig, second.expense)
            #expect(model.content?.isPossibleDuplicate == true)
        }
    }

    // MARK: - Tiles

    @Test func aPaymentWithoutAnOverrideShowsTheDefaultSetInOrder() async throws {
        try await withRig { rig in
            let payment = try await rig.log().expense
            let model = await loadedModel(rig, payment)
            #expect(tileIDs(model) == CategoryCatalog.suggestedDefaultCategoryIDs)
            #expect(model.content?.tiles.contains { $0.isSuggested } == false)
        }
    }

    @Test func aCardOverrideReplacesTheDefaultSetAndKeepsItsOrder() async throws {
        try await withRig { rig in
            let catalog = rig.dependencies.quickSets!
            let payment = try await rig.log(cardName: "UBB Visa").expense
            let cardID = try #require(payment.cardID)
            try await catalog.applyQuickSet(.add(categoryID: id("pets"), to: .card(cardID)), at: Date())
            try await catalog.applyQuickSet(.add(categoryID: id("fuel"), to: .card(cardID)), at: Date())
            try await catalog.applyQuickSet(.add(categoryID: id("kids"), to: .card(cardID)), at: Date())
            try await catalog.applyQuickSet(.reorder(.card(cardID), to: [id("kids"), id("pets"), id("fuel")]), at: Date())

            let model = await loadedModel(rig, payment)
            #expect(tileIDs(model) == [id("kids"), id("pets"), id("fuel")])

            // Another card, and a payment without a card, still use the default set (4.2, 4.3).
            let other = try await rig.log(cardName: "DSK").expense
            let cardless = try await rig.log(cardName: nil).expense
            for fallback in [other, cardless] {
                let reloaded = await loadedModel(rig, fallback)
                #expect(tileIDs(reloaded) == CategoryCatalog.suggestedDefaultCategoryIDs)
            }
        }
    }

    // MARK: - Suggestions

    @Test func aSuggestionOutsideTheQuickSetIsAddedOnceAndMarked() async throws {
        try await withRig { rig in
            let earlier = try await rig.log(merchant: "Zoo Plus").expense
            try await rig.repository.assign(categoryID: id("pets"), to: earlier.id, at: Date())
            let payment = try await rig.log(merchant: "zoo plus").expense

            let model = await loadedModel(rig, payment)
            let tiles = try #require(model.content?.tiles)
            #expect(tiles.map(\.id) == CategoryCatalog.suggestedDefaultCategoryIDs + [id("pets")])
            #expect(tiles.filter(\.isSuggested).map(\.id) == [id("pets")])
        }
    }

    @Test func aSuggestionAlreadyInTheQuickSetNeverDuplicatesATile() async throws {
        try await withRig { rig in
            let food = id("food")
            let earlier = try await rig.log(merchant: "Lidl").expense
            try await rig.repository.assign(categoryID: food, to: earlier.id, at: Date())
            let payment = try await rig.log(merchant: "Lidl").expense

            let model = await loadedModel(rig, payment)
            let tiles = try #require(model.content?.tiles)
            #expect(tiles.map(\.id) == CategoryCatalog.suggestedDefaultCategoryIDs)
            #expect(tiles.filter { $0.id == food }.count == 1)
            #expect(tiles.first { $0.id == food }?.isSuggested == true)
        }
    }

    @Test func anArchivedCategoryIsNeitherATileASuggestionNorListed() async throws {
        try await withRig { rig in
            let earlier = try await rig.log(merchant: "Zoo Plus").expense
            try await rig.repository.assign(categoryID: id("pets"), to: earlier.id, at: Date())
            try await rig.dependencies.categories!.archiveCategory(id: id("pets"), at: Date())
            try await rig.dependencies.categories!.archiveCategory(id: id("food"), at: Date())

            let payment = try await rig.log(merchant: "Zoo Plus").expense
            let model = await loadedModel(rig, payment)
            let archived: Set = [id("pets"), id("food")]
            let content = try #require(model.content)
            #expect(Set(content.tiles.map(\.id)).isDisjoint(with: archived))
            #expect(content.tiles.allSatisfy { !$0.isSuggested })
            #expect(Set(content.moreCategories.map(\.id)).isDisjoint(with: archived))
        }
    }

    @Test func moreCategoriesListsEveryActiveCategory() async throws {
        try await withRig { rig in
            let payment = try await rig.log().expense
            let model = await loadedModel(rig, payment)
            #expect(model.content?.moreCategories.count == CategoryCatalog.builtIn.count)
        }
    }

    // MARK: - Load states

    @Test func aDeletedPaymentIsReportedAsNoLongerExisting() async throws {
        try await withRig { rig in
            let payment = try await rig.log().expense
            let model = await loadedModel(rig, payment)
            #expect(model.content != nil)
            try await rig.repository.delete(id: payment.id)
            await model.retry()
            #expect(model.state == .expenseMissing)

            let unknown = CategoryPickerModel(expenseID: UUID(), store: store(rig))
            await unknown.retry()
            #expect(unknown.state == .expenseMissing)
        }
    }

    @Test func aFailingStoreLeavesTheFirstLoadFailed() async {
        let model = CategoryPickerModel(expenseID: UUID(), store: FailingPickerStore())
        #expect(model.state == .loading)
        await model.retry()
        #expect(model.state == .failed)
    }

    // MARK: - Choosing

    @Test func loadingAndProjectingNeverChangeThePayment() async throws {
        try await withRig { rig in
            let payment = try await rig.log().expense
            let model = await loadedModel(rig, payment)
            await model.retry()
            _ = model.content?.tiles
            let stored = try await rig.repository.expense(id: payment.id)
            #expect(stored == payment)
            #expect(stored?.categoryID == nil)
        }
    }

    @Test func chooseAssignsThePersistedCategoryAtTheClockTime() async throws {
        try await withRig { rig in
            let payment = try await rig.log().expense
            let model = await loadedModel(rig, payment)
            let result = await model.choose(id("food"))
            #expect(result == .assigned)
            let stored = try await rig.repository.expense(id: payment.id)
            #expect(stored?.categoryID == id("food"))
            #expect(stored?.categorizedAt == Self.chosenAt)
            #expect(model.content?.expense.categoryID == id("food"))
        }
    }

    @Test func choosingWithoutAnAmountOrAnArchivedCategoryChangesNothing() async throws {
        try await withRig { rig in
            let noAmount = try await rig.log(amount: nil).expense
            let model = await loadedModel(rig, noAmount)
            let needsAmount = await model.choose(id("food"))
            #expect(needsAmount == .needsAmount)
            let unchanged = try await rig.repository.expense(id: noAmount.id)
            #expect(unchanged?.categoryID == nil)

            try await rig.dependencies.categories!.archiveCategory(id: id("pets"), at: Date())
            let payment = try await rig.log().expense
            let other = await loadedModel(rig, payment)
            let archived = await other.choose(id("pets"))
            #expect(archived == .categoryUnavailable)
            let stillPending = try await rig.repository.expense(id: payment.id)
            #expect(stillPending?.categoryID == nil)
        }
    }

    @Test func choosingForADeletedPaymentReportsItMissing() async throws {
        try await withRig { rig in
            let payment = try await rig.log().expense
            let model = await loadedModel(rig, payment)
            try await rig.repository.delete(id: payment.id)
            let result = await model.choose(id("food"))
            #expect(result == .expenseMissing)
            #expect(model.state == .expenseMissing)
        }
    }

    // MARK: - Supplying a missing amount or card
    private func eur(_ text: String) -> Money {
        Money(amount: Decimal(string: text, locale: Locale(identifier: "en_US_POSIX"))!, currency: .eur)
    }
    @Test func aTypedAmountIsSavedAndLetsTheUserChoose() async throws {
        try await withRig { rig in
            // "abc" cannot be read, so the capture keeps its raw text and has no amount.
            let payment = try await rig.log(amount: "abc").expense
            #expect(payment.money == nil && payment.rawAmountText == "abc")
            let model = await loadedModel(rig, payment)
            let blocked = await model.choose(id("food"))
            #expect(blocked == .needsAmount)
            let saved = await model.setAmount("12,50")
            #expect(saved == .saved)
            let loaded = try await rig.repository.expense(id: payment.id)
            let stored = try #require(loaded)
            #expect(stored.money == eur("12.5"))
            #expect(stored.rawAmountText == nil)
            // Saving the amount does not file the payment (requirement 10.9).
            #expect(stored.categoryID == nil)
            #expect(model.content?.needsAmount == false)
            let chosen = await model.choose(id("food"))
            #expect(chosen == .assigned)
        }
    }
    /// Requirements 10.15 and 23.7: the text Wallet sent is shown while the amount is unreadable.
    @Test func anUnreadableAmountShowsWhatWalletSentUntilAValidAmountIsSaved() async throws {
        try await withRig { rig in
            let payment = try await rig.log(amount: "  twelve euros  ").expense
            let model = await loadedModel(rig, payment)
            #expect(model.content?.unreadableAmountText == "twelve euros")
            #expect(model.content?.needsAmount == true)
            let saved = await model.setAmount("12,50")
            #expect(saved == .saved)
            #expect(model.content?.unreadableAmountText == nil)
        }
    }
    @Test func noWalletTextIsShownWhenWalletSentNoAmountOrAReadableOne() async throws {
        try await withRig { rig in
            let noAmount = try await rig.log(amount: nil).expense
            let none = await loadedModel(rig, noAmount)
            #expect(none.content?.needsAmount == true && none.content?.unreadableAmountText == nil)
            let blankAmount = try await rig.log(amount: "   ").expense
            let blank = await loadedModel(rig, blankAmount)
            #expect(blank.content?.unreadableAmountText == nil)
            let readableAmount = try await rig.log(amount: "12.50").expense
            let readable = await loadedModel(rig, readableAmount)
            #expect(readable.content?.unreadableAmountText == nil)
        }
    }
    @Test func theUnreadableTextDoesNotLetTheUserChooseWithoutAValidAmount() async throws {
        try await withRig { rig in
            let payment = try await rig.log(amount: "abc").expense
            let model = await loadedModel(rig, payment)
            #expect(model.content?.unreadableAmountText == "abc")
            let blocked = await model.choose(id("food"))
            #expect(blocked == .needsAmount)
            let invalid = await model.setAmount("abc")
            #expect(invalid == .invalidAmount(.unreadable))
            let stillBlocked = await model.choose(id("food"))
            #expect(stillBlocked == .needsAmount)
            #expect(model.content?.unreadableAmountText == "abc")
        }
    }
    @Test func anInvalidAmountChangesNothing() async throws {
        try await withRig { rig in
            let payment = try await rig.log(amount: nil).expense
            let model = await loadedModel(rig, payment)
            let cases: [(String, AmountEntry.Issue)] = [("", .empty), ("0", .notPositive), ("x", .unreadable)]
            for (text, issue) in cases {
                let result = await model.setAmount(text)
                #expect(result == .invalidAmount(issue), "\(text)")
            }
            let stored = try await rig.repository.expense(id: payment.id)
            #expect(stored == payment)
        }
    }
    @Test func theRepositoryRefusesAZeroAmountAndAnUnknownCard() async throws {
        try await withRig { rig in
            let payment = try await rig.log(amount: nil).expense
            do {
                try await rig.repository.apply(.amount(eur("0")), to: payment.id, at: Date())
                Issue.record("a zero amount was saved")
            } catch { #expect(error as? RepositoryError == .invalidAmount) }
            do {
                try await rig.repository.apply(.card(UUID()), to: payment.id, at: Date())
                Issue.record("an unknown card was linked")
            } catch { #expect(error as? RepositoryError == .notFound) }
            let stored = try await rig.repository.expense(id: payment.id)
            #expect(stored == payment)
        }
    }
    @Test func aChosenCardIsLinkedAndChangesNothingElse() async throws {
        try await withRig { rig in
            _ = try await rig.log(cardName: "UBB Visa")
            let cards = try await rig.dependencies.quickSets!.cards()
            let cardID = try #require(cards.first?.id)
            let payment = try await rig.log(amount: nil, cardName: nil).expense
            let model = await loadedModel(rig, payment)
            guard case .missing(let choices) = model.content?.card else { Issue.record("expected a missing card"); return }
            #expect(choices == cards)
            let result = await model.selectCard(cardID)
            #expect(result == .saved)
            let loaded = try await rig.repository.expense(id: payment.id)
            let stored = try #require(loaded)
            var expected = payment
            expected.cardID = cardID
            expected.modifiedAt = Self.chosenAt
            #expect(stored == expected)
            guard case .linked(let linked) = model.content?.card else { Issue.record("expected a linked card"); return }
            #expect(linked.id == cardID)
        }
    }
    @Test func editingADeletedPaymentReportsItMissing() async throws {
        try await withRig { rig in
            let payment = try await rig.log(amount: nil).expense
            let model = await loadedModel(rig, payment)
            try await rig.repository.delete(id: payment.id)
            let result = await model.setAmount("5")
            #expect(result == .expenseMissing)
            #expect(model.state == .expenseMissing)
        }
    }
    @Test func aStoreThatCannotSaveReportsAFailedEditAndKeepsTheScreen() async throws {
        try await withRig { rig in
            let payment = try await rig.log(amount: nil).expense
            let model = CategoryPickerModel(expenseID: payment.id, store: SaveFailingStore(base: store(rig)))
            await model.retry()
            let result = await model.setAmount("5")
            #expect(result == .failed)
            #expect(model.content?.needsAmount == true)
            #expect(!model.isSaving)
        }
    }
    @Test func discardingDeletesThePaymentAndReturnsExactlyWhatWasStored() async throws {
        try await withRig { rig in
            let payment = try await rig.log().expense
            let model = await loadedModel(rig, payment)
            #expect(await model.discard() == .discarded(payment))
            let stored = try await rig.repository.expense(id: payment.id)
            #expect(stored == nil)
            // A second discard finds nothing left to delete.
            #expect(await model.discard() == .expenseMissing)
            #expect(model.state == .expenseMissing)
        }
    }
    @Test func aStoreThatCannotDeleteReportsAFailedDiscardAndKeepsThePayment() async throws {
        try await withRig { rig in
            let payment = try await rig.log().expense
            let model = CategoryPickerModel(expenseID: payment.id, store: SaveFailingStore(base: store(rig)))
            await model.retry()
            #expect(await model.discard() == .failed)
            #expect(model.content != nil && !model.isSaving)
            let stored = try await rig.repository.expense(id: payment.id)
            #expect(stored == payment)
        }
    }
    @Test func editsAreIgnoredBeforeThePaymentHasLoaded() async {
        let model = CategoryPickerModel(expenseID: UUID(), store: FailingPickerStore())
        let amount = await model.setAmount("5")
        let card = await model.selectCard(UUID())
        #expect(amount == .ignored && card == .ignored)
        #expect(await model.discard() == .ignored)
    }
    // MARK: - Live updates

    @Test func renamingACategoryWhileOpenUpdatesTheTiles() async throws {
        try await withRig { rig in
            let payment = try await rig.log().expense
            let model = CategoryPickerModel(expenseID: payment.id, store: store(rig))
            try await observing({ await model.observe() }, during: {
                let loaded = await eventually { model.content != nil }
                #expect(loaded)

                try await rig.dependencies.categories!.renameCategory(id: id("food"), to: "Dining", at: Date())
                let renamed = await eventually { model.content?.tiles.contains { $0.category.name == "Dining" } == true }
                #expect(renamed)
            })
        }
    }
}

/// A store that cannot be read, for the failed load state.
private struct FailingPickerStore: CategoryPickerStoring {
    func expense(id: UUID) async throws -> ExpenseSnapshot? { throw PersistenceError.storeUnavailable("test") }
    func history() async throws -> [ExpenseSnapshot] { throw PersistenceError.storeUnavailable("test") }
    func categories() async throws -> [CategorySnapshot] { throw PersistenceError.storeUnavailable("test") }
    func cards() async throws -> [CardSnapshot] { throw PersistenceError.storeUnavailable("test") }
    func quickSets() async throws -> QuickSetState { throw PersistenceError.storeUnavailable("test") }
    func changes() -> AsyncStream<Void> { AsyncStream { $0.finish() } }
    func assign(categoryID: UUID, to expenseID: UUID, at date: Date) async throws {
        throw PersistenceError.storeUnavailable("test")
    }
    func apply(_ edit: PendingPaymentEdit, to expenseID: UUID, at date: Date) async throws {
        throw PersistenceError.storeUnavailable("test")
    }
    func discard(id: UUID) async throws -> ExpenseSnapshot { throw PersistenceError.storeUnavailable("test") }
}
/// A readable store whose saves fail, for the failed-edit result.
private struct SaveFailingStore: CategoryPickerStoring {
    let base: LiveCategoryPickerStore
    func expense(id: UUID) async throws -> ExpenseSnapshot? { try await base.expense(id: id) }
    func history() async throws -> [ExpenseSnapshot] { try await base.history() }
    func categories() async throws -> [CategorySnapshot] { try await base.categories() }
    func cards() async throws -> [CardSnapshot] { try await base.cards() }
    func quickSets() async throws -> QuickSetState { try await base.quickSets() }
    func changes() -> AsyncStream<Void> { base.changes() }
    func assign(categoryID: UUID, to expenseID: UUID, at date: Date) async throws { throw PersistenceError.storeUnavailable("test") }
    func apply(_ edit: PendingPaymentEdit, to expenseID: UUID, at date: Date) async throws { throw PersistenceError.storeUnavailable("test") }
    func discard(id: UUID) async throws -> ExpenseSnapshot { throw PersistenceError.storeUnavailable("test") }
}
