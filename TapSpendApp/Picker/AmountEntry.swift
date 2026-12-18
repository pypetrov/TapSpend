import ExpenseCore
import Foundation
/// Turns the text typed into the picker's amount field into money, using the same parser as the
/// capture path so "12,50", "€12.50" and "1 234.5" mean the same here as they do there.
enum AmountEntry {
    /// Why typed text cannot be saved as an amount.
    enum Issue: Error, Equatable {
        case empty
        /// Zero, or a minus sign or parentheses.
        case notPositive
        /// Anything else the parser rejects: letters, mixed currencies, a malformed or oversized number.
        case unreadable
        var message: String {
            switch self {
            case .empty: String(localized: "picker.amount.issue.empty")
            case .notPositive: String(localized: "picker.amount.issue.notPositive")
            case .unreadable: String(localized: "picker.amount.issue.unreadable")
            }
        }
    }
    /// `defaultCurrency` applies when the text carries no currency symbol or code.
    static func parse(_ text: String, defaultCurrency: CurrencyCode) -> Result<Money, Issue> {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .failure(.empty) }
        switch AmountParser().parse(trimmed, defaultCurrency: defaultCurrency) {
        case .success(let money): return .success(money)
        case .failure(.notPositive): return .failure(.notPositive)
        case .failure: return .failure(.unreadable)
        }
    }
}
