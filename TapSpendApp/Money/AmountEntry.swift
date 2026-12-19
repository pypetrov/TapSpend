import ExpenseCore
import Foundation
/// Turns the text typed into an amount field (the picker's, the expense form's) into money, using the
/// same parser as the capture path so "12,50", "€12.50" and "1 234.5" mean the same everywhere.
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
            case .empty: String(localized: "amount.issue.empty")
            case .notPositive: String(localized: "amount.issue.notPositive")
            case .unreadable: String(localized: "amount.issue.unreadable")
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

    /// The text an amount field shows for an amount that is already stored: exact digits with the
    /// currency's number of fraction digits, no grouping, and the locale's decimal separator when
    /// that is "." or ",". `parse` reads it back to the same amount.
    static func editableText(for money: Money, locale: Locale = .current) -> String {
        let parts = DecimalCodec.encode(money.amount).split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false)
        let integer = String(parts[0])
        let digits = CurrencyMetadata.fractionDigits(for: money.currency)
        guard digits > 0 else { return integer }
        let stored = parts.count > 1 ? String(parts[1]) : ""
        let fraction = stored + String(repeating: "0", count: max(0, digits - stored.count))
        let localeSeparator = locale.decimalSeparator ?? "."
        let separator = [".", ","].contains(localeSeparator) ? localeSeparator : "."
        return integer + separator + fraction
    }
}
