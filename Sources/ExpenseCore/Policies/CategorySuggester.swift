import Foundation

/// Suggests a category for a merchant from how the user filed it last time (requirement 10.7).
/// A suggestion is only ever displayed; it is never applied without a tap.
public struct CategorySuggester: Sendable {
    public init() {}

    /// The category of the most recently categorised expense whose normalised merchant matches.
    ///
    /// Ties on the categorisation time are broken by the larger expense identifier so the
    /// answer never depends on input order. Expenses filed under a category outside
    /// `activeCategoryIDs` (for example an archived one) are ignored; pass nil to allow all.
    public func suggestion(
        merchant: String,
        history: [ExpenseSnapshot],
        activeCategoryIDs: Set<UUID>? = nil
    ) -> UUID? {
        let key = TextNormalizer.walletOrMerchant(merchant)
        guard !key.isEmpty else { return nil }

        var best: (date: Date, id: String, category: UUID)?
        for expense in history {
            guard expense.normalizedMerchant == key,
                  let category = expense.categoryID,
                  let filedAt = expense.categorizedAt,
                  activeCategoryIDs?.contains(category) ?? true
            else { continue }
            let candidate = (date: filedAt, id: expense.id.uuidString, category: category)
            if let current = best {
                if candidate.date > current.date || (candidate.date == current.date && candidate.id > current.id) {
                    best = candidate
                }
            } else {
                best = candidate
            }
        }
        return best?.category
    }
}

/// What the picker shows: the applicable quick categories, plus the suggestion if it is not
/// already among them (requirement 10.8). The suggestion appears exactly once.
public struct PickerProjection: Equatable, Sendable {
    public let categoryIDs: [UUID]
    public let suggestedID: UUID?

    public init(quickSet: [UUID], suggestion: UUID?) {
        if let suggestion, !quickSet.contains(suggestion) {
            categoryIDs = quickSet + [suggestion]
        } else {
            categoryIDs = quickSet
        }
        suggestedID = suggestion
    }
}
