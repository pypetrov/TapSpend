import Foundation

/// Which currency the Activity chart plots when the matching expenses use several (requirement 33.4).
public enum PlottedCurrency {
    /// The default currency when some matching expense with an amount uses it, otherwise the currency with the
    /// most such expenses; a tie goes to the lower currency code, so the answer never depends on input order.
    /// Nil when no matching expense has an amount.
    public static func choose(from expenses: [ExpenseSnapshot], defaultCurrency: CurrencyCode) -> CurrencyCode? {
        var counts: [CurrencyCode: Int] = [:]
        for money in expenses.compactMap(\.money) { counts[money.currency, default: 0] += 1 }
        if counts[defaultCurrency] != nil { return defaultCurrency }
        return counts.min { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }?.key
    }
}
