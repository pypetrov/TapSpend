import Foundation

/// The Activity search (requirement 27.9): keeps the expenses whose normalized merchant contains the
/// normalized search text, in their original order.
public struct MerchantSearch: Sendable {
    public init() {}

    /// Empty or whitespace-only text keeps everything. An expense without a merchant matches only that.
    /// Both sides use `TextNormalizer.walletOrMerchant`, so case, diacritics and spacing never matter.
    public func filter(_ expenses: [ExpenseSnapshot], text: String) -> [ExpenseSnapshot] {
        let needle = TextNormalizer.walletOrMerchant(text)
        guard !needle.isEmpty else { return expenses }
        return expenses.filter { expense in
            guard let merchant = expense.merchant else { return false }
            return TextNormalizer.walletOrMerchant(merchant).contains(needle)
        }
    }
}
