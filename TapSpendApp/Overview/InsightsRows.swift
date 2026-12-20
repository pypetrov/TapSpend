import ExpenseCore
import Foundation

/// One line of a breakdown, with everything already written as text. The views only lay it out.
struct InsightsRow: Identifiable, Equatable {
    /// What the leading icon shows. Both kinds use the category palette's color tokens.
    enum Icon: Equatable {
        case category(symbolName: String, colorToken: String)
        case card(colorToken: String)
    }

    /// Unique within its breakdown: a category's built-in key or id, `uncategorized`, a card's id or `unknown`.
    let id: String
    /// The accessibility identifier, such as `insights.category.groceries`.
    let identifier: String
    let title: String
    let icon: Icon
    let amountText: String
    /// The share of the currency total for display, such as "33.3%". Nil for card rows, which show no share.
    let shareText: String?
    let countText: String
    /// The whole row for VoiceOver, such as "Groceries, €42.50, 35 percent, 4 expenses".
    let accessibilityLabel: String
}

/// Everything the Overview shows for one currency. Sections of different currencies are never combined.
struct InsightsSection: Identifiable, Equatable {
    let currency: CurrencyCode
    let totalText: String
    let countText: String
    /// The total and the number of expenses for VoiceOver, such as "Total, €120.00, 6 expenses".
    let totalAccessibilityLabel: String
    let categoryRows: [InsightsRow]
    let cardRows: [InsightsRow]
    /// The currency's spending over the period, one bar per day or month.
    let chart: InsightsChart

    var id: String { currency.rawValue }
}
