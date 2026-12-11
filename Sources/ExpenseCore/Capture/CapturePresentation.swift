import Foundation

/// The values shown for one captured payment in an intent dialog or a notification.
/// Formatting happens here once, so both surfaces agree (requirements 6.9, 9.2, 17.4).
/// Placeholder wording is deliberately not here: the app maps each case to String Catalog text (17.6).
public struct CapturePresentation: Hashable, Sendable {
    public enum Amount: Hashable, Sendable {
        /// Already formatted in the money's currency with the formatter's locale.
        case formatted(String)
        /// Missing or rejected amount ("Amount needs review").
        case needsReview
    }
    public enum Merchant: Hashable, Sendable {
        case named(String)
        case unknown
    }
    public enum Card: Hashable, Sendable {
        case named(String)
        case none
    }

    public let amount: Amount
    public let merchant: Merchant
    public let card: Card

    public init(money: Money?, merchant: String?, cardName: String?, formatter: MoneyFormatter = MoneyFormatter()) {
        if let money {
            amount = .formatted(formatter.string(for: money))
        } else {
            amount = .needsReview
        }
        if let text = Self.cleaned(merchant) { self.merchant = .named(text) } else { self.merchant = .unknown }
        if let text = Self.cleaned(cardName) { card = .named(text) } else { card = .none }
    }

    public init(expense: ExpenseSnapshot, cardName: String?, formatter: MoneyFormatter = MoneyFormatter()) {
        self.init(money: expense.money, merchant: expense.merchant, cardName: cardName, formatter: formatter)
    }

    /// Trims surrounding whitespace and newlines; blank text counts as missing.
    static func cleaned(_ text: String?) -> String? {
        guard let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { return nil }
        return trimmed
    }
}
