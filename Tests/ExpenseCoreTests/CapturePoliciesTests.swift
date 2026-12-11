import Foundation
import Testing
@testable import ExpenseCore

private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
private func at(_ seconds: Double) -> Date { t0.addingTimeInterval(seconds) }
private func eur(_ amount: String) -> Money { Money(amount: Decimal(string: amount)!, currency: .eur) }

@Suite("Duplicate detection")
struct DuplicateDetectorTests {
    private let detector = DuplicateDetector()
    private let card = UUID()

    private func expense(_ seconds: Double, amount: String? = "12.50", merchant: String? = "Lidl", card: UUID? = nil) -> ExpenseSnapshot {
        ExpenseSnapshot(money: amount.map(eur), merchant: merchant, paymentDate: at(seconds), cardID: card)
    }

    @Test func identicalPaymentWithinTheWindowIsFlagged() {
        #expect(detector.isPossibleDuplicate(expense(30, card: card), of: expense(0, card: card)))
    }

    @Test func theWindowIsZeroThroughSixtySecondsInclusive() {
        let prior = expense(0, card: card)
        #expect(detector.isPossibleDuplicate(expense(0, card: card), of: prior))
        #expect(detector.isPossibleDuplicate(expense(60, card: card), of: prior))
        #expect(!detector.isPossibleDuplicate(expense(60.001, card: card), of: prior))
        #expect(!detector.isPossibleDuplicate(expense(-1, card: card), of: prior))   // prior must come first
    }

    @Test func anyDifferenceMeansNoDuplicate() {
        let prior = expense(0, card: card)
        #expect(!detector.isPossibleDuplicate(expense(10, amount: "12.51", card: card), of: prior))
        #expect(!detector.isPossibleDuplicate(expense(10, merchant: "Billa", card: card), of: prior))
        #expect(!detector.isPossibleDuplicate(expense(10, card: UUID()), of: prior))
        #expect(!detector.isPossibleDuplicate(expense(10, card: nil), of: prior))
        var otherCurrency = expense(10, card: card)
        otherCurrency.money = Money(amount: Decimal(string: "12.50")!, currency: .usd)
        #expect(!detector.isPossibleDuplicate(otherCurrency, of: prior))
    }

    @Test func merchantMatchingIgnoresCaseAndSpacing() {
        #expect(detector.isPossibleDuplicate(expense(5, merchant: "  LIDL ", card: card), of: expense(0, merchant: "lidl", card: card)))
    }

    @Test func equalAmountsWithDifferentScaleStillMatch() {
        #expect(detector.isPossibleDuplicate(expense(5, amount: "12.5", card: card), of: expense(0, amount: "12.50", card: card)))
    }

    @Test func missingValuesOnlyMatchMissingValues() {
        #expect(detector.isPossibleDuplicate(expense(5, amount: nil, merchant: nil), of: expense(0, amount: nil, merchant: nil)))
        #expect(!detector.isPossibleDuplicate(expense(5, amount: nil, merchant: nil), of: expense(0, amount: "1", merchant: nil)))
        #expect(!detector.isPossibleDuplicate(expense(5, merchant: nil), of: expense(0, merchant: "Lidl")))
    }

    @Test func historyCheckIgnoresTheCandidateItself() {
        let candidate = expense(5)
        #expect(!detector.isPossibleDuplicate(candidate, among: [candidate]))
        #expect(detector.isPossibleDuplicate(candidate, among: [candidate, expense(0)]))
    }
}

@Suite("Category suggestion and picker projection")
struct SuggestionTests {
    private let suggester = CategorySuggester()
    private let groceries = UUID(), food = UUID(), coffee = UUID()

    private func filed(_ merchant: String, _ category: UUID, at seconds: Double) -> ExpenseSnapshot {
        ExpenseSnapshot(money: eur("5"), merchant: merchant, paymentDate: at(0), categorizedAt: at(seconds), categoryID: category)
    }

    @Test func mostRecentlyFiledCategoryWins() {
        let history = [filed("Lidl", groceries, at: 10), filed("lidl", food, at: 20), filed("Lidl", coffee, at: 15)]
        #expect(suggester.suggestion(merchant: " LIDL ", history: history) == food)
    }

    @Test func noMatchMeansNoSuggestion() {
        #expect(suggester.suggestion(merchant: "Billa", history: [filed("Lidl", food, at: 1)]) == nil)
        #expect(suggester.suggestion(merchant: "", history: [filed("", food, at: 1)]) == nil)
        #expect(suggester.suggestion(merchant: "Lidl", history: []) == nil)
    }

    @Test func pendingPaymentsAreNotEvidence() {
        let pending = ExpenseSnapshot(money: eur("5"), merchant: "Lidl", paymentDate: at(0))
        #expect(suggester.suggestion(merchant: "Lidl", history: [pending]) == nil)
    }

    @Test func archivedCategoriesAreNotSuggested() {
        let history = [filed("Lidl", groceries, at: 10), filed("Lidl", food, at: 20)]
        #expect(suggester.suggestion(merchant: "Lidl", history: history, activeCategoryIDs: [groceries]) == groceries)
        #expect(suggester.suggestion(merchant: "Lidl", history: history, activeCategoryIDs: []) == nil)
    }

    @Test func equalTimestampsAreBrokenDeterministically() {
        let a = filed("Lidl", groceries, at: 10), b = filed("Lidl", food, at: 10)
        #expect(suggester.suggestion(merchant: "Lidl", history: [a, b]) == suggester.suggestion(merchant: "Lidl", history: [b, a]))
    }

    @Test func projectionAddsTheSuggestionOnlyWhenMissing() {
        let inside = PickerProjection(quickSet: [groceries, food], suggestion: food)
        #expect(inside.categoryIDs == [groceries, food])
        #expect(inside.suggestedID == food)
        let outside = PickerProjection(quickSet: [groceries, food], suggestion: coffee)
        #expect(outside.categoryIDs == [groceries, food, coffee])
        #expect(PickerProjection(quickSet: [groceries], suggestion: nil).categoryIDs == [groceries])
    }
}

@Suite("Picker reducer")
struct PickerReducerTests {
    private let category = UUID(), other = UUID()
    private var active: Set<UUID> { [category, other] }
    private func open(money: Money? = eur("5")) -> PickerState { PickerState(money: money) }

    @Test func chooseAssignsAnActiveCategoryAndFinishes() {
        let result = PickerReducer.reduce(open(), .choose(category), activeCategoryIDs: active)
        #expect(result.categoryID == category)
        #expect(result.phase == .finished(.categorized))
    }

    @Test func chooseNeedsAnAmountAndAnActiveCategory() {
        #expect(PickerReducer.reduce(open(money: nil), .choose(category), activeCategoryIDs: active).categoryID == nil)
        #expect(PickerReducer.reduce(open(), .choose(UUID()), activeCategoryIDs: active).categoryID == nil)
        let fixed = PickerReducer.reduce(open(money: nil), .setAmount(eur("7")), activeCategoryIDs: active)
        #expect(PickerReducer.reduce(fixed, .choose(category), activeCategoryIDs: active).categoryID == category)
    }

    @Test func skipAndDiscardLeaveThePaymentPending() {
        #expect(PickerReducer.reduce(open(), .skip, activeCategoryIDs: active).categoryID == nil)
        let discarded = PickerReducer.reduce(open(), .discard, activeCategoryIDs: active)
        #expect(discarded.phase == .finished(.discarded))
        let restored = PickerReducer.reduce(discarded, .undoDiscard, activeCategoryIDs: active)
        #expect(restored.phase == .choosing)
        #expect(restored.categoryID == nil)
    }

    @Test func finishedPickersIgnoreFurtherActions() {
        let done = PickerReducer.reduce(open(), .choose(category), activeCategoryIDs: active)
        #expect(PickerReducer.reduce(done, .choose(other), activeCategoryIDs: active) == done)
        #expect(PickerReducer.reduce(done, .skip, activeCategoryIDs: active) == done)
        #expect(PickerReducer.reduce(done, .undoDiscard, activeCategoryIDs: active) == done)
    }

    @Test func moreCategoriesToggles() {
        let more = PickerReducer.reduce(open(), .showAllCategories, activeCategoryIDs: active)
        #expect(more.phase == .showingAllCategories)
        #expect(PickerReducer.reduce(more, .hideAllCategories, activeCategoryIDs: active).phase == .choosing)
        #expect(PickerReducer.reduce(more, .choose(category), activeCategoryIDs: active).categoryID == category)
    }

    @Test func selectingACardSetsIt() {
        let card = UUID()
        #expect(PickerReducer.reduce(open(), .selectCard(card), activeCategoryIDs: active).cardID == card)
    }
}

@Suite("Pending ordering")
struct PendingSorterTests {
    @Test func oldestFirstWithStableTies() {
        let a = ExpenseSnapshot(id: UUID(uuidString: "00000000-0000-0000-0000-000000000002")!, paymentDate: at(10))
        let b = ExpenseSnapshot(id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!, paymentDate: at(10))
        let c = ExpenseSnapshot(paymentDate: at(5))
        #expect(PendingSorter.sorted([a, b, c]).map(\.id) == [c.id, b.id, a.id])
    }

    @Test func pendingFiltersOutCategorisedExpenses() {
        let pending = ExpenseSnapshot(paymentDate: at(1))
        let filed = ExpenseSnapshot(paymentDate: at(0), categoryID: UUID())
        #expect(PendingSorter.pending(from: [filed, pending]).map(\.id) == [pending.id])
    }
}
