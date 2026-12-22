import ExpenseCore
import Foundation

/// Everything the picker shows for one payment, derived from stored values by pure rules.
/// Building it never writes anything (requirement 10.9).
struct CategoryPickerContent: Equatable {
    /// The payment's card, or the means to choose one (requirements 10.2 and 10.3).
    enum Card: Equatable {
        case linked(CardSnapshot)
        /// No card, or one that no longer exists. `choices` lists the registered cards.
        case missing(choices: [CardSnapshot])
    }

    /// One quick-category button.
    struct Tile: Identifiable, Equatable {
        let category: CategorySnapshot
        let isSuggested: Bool
        var id: UUID { category.id }
    }

    let expense: ExpenseSnapshot
    /// The formatted amount, or `.needsReview` while the payment has none.
    let amount: CapturePresentation.Amount
    let merchant: CapturePresentation.Merchant
    let card: Card
    /// The quick categories in saved order, then the suggestion if it was not among them (4.1 to 4.3, 10.1, 10.8).
    let tiles: [Tile]
    /// Every active category, for "More categories" (requirement 10.10).
    let moreCategories: [CategorySnapshot]

    /// True while the payment has no amount: the UI must offer amount entry before a choice (10.15).
    var needsAmount: Bool { expense.money == nil }
    /// The amount text Wallet sent when it could not be read, shown beside the amount editor so the user
    /// can type it correctly (requirements 10.15 and 23.7). Nil when the amount is valid or none was sent.
    var unreadableAmountText: String? {
        guard needsAmount, let text = expense.rawAmountText?.trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty else { return nil }
        return text
    }
    /// The category the payment is filed under, once it is (it is never set by opening the picker).
    var assignedCategoryID: UUID? { expense.categoryID }
    var isPossibleDuplicate: Bool { expense.isPossibleDuplicate }

    init(
        expense: ExpenseSnapshot,
        categories: [CategorySnapshot],
        cards: [CardSnapshot],
        quickSets: QuickSetState,
        history: [ExpenseSnapshot],
        formatter: MoneyFormatter
    ) {
        let active = categories.filter(\.isActive)
        let byID = Dictionary(uniqueKeysWithValues: active.map { ($0.id, $0) })

        let linked = cards.first { $0.id == expense.cardID }
        self.expense = expense
        let presentation = CapturePresentation(expense: expense, cardName: linked?.displayName, formatter: formatter)
        amount = presentation.amount
        merchant = presentation.merchant
        card = linked.map(Card.linked) ?? .missing(choices: cards)

        // An archived category is dropped even if a stale quick set still lists it (requirement 2.6).
        let quickIDs = QuickSetPolicy().categories(for: expense.cardID, in: quickSets).filter { byID[$0] != nil }
        let suggestion = expense.merchant.flatMap {
            CategorySuggester().suggestion(merchant: $0, history: history, activeCategoryIDs: Set(byID.keys))
        }
        let projection = PickerProjection(quickSet: quickIDs, suggestion: suggestion)
        tiles = projection.categoryIDs.compactMap { id in
            byID[id].map { Tile(category: $0, isSuggested: id == projection.suggestedID) }
        }
        moreCategories = active.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}
