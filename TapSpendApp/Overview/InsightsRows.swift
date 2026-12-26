import ExpenseCore
import Foundation

/// One line of a breakdown, with everything already written as text. The views only lay it out.
struct InsightsRow: Identifiable, Equatable {
    /// What the leading icon shows. Both kinds use the category palette's color tokens.
    enum Icon: Equatable {
        case category(symbolName: String, colorToken: String)
        case card(colorToken: String)
        /// A merchant: a shop symbol on the neutral color.
        case merchant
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
    /// The total as a `Double`, only to size the category's donut sector. Nil for card and merchant rows.
    var plotValue: Double? = nil
    /// The payments behind the row on the Activity tab (requirement 34). Nil for the Unknown card, which the
    /// Filter_State cannot express (34.4).
    var focus: ActivityFocus? = nil
}

/// The Insights tab's extra lines for one currency: the average per day, the change from the preceding
/// period and the top merchants (requirements 27.14 to 27.16). Already written as text.
struct InsightsExtrasText: Equatable {
    /// The average spending per started day, such as "€4.20".
    let averageText: String
    /// "Average per day, €4.20" for VoiceOver.
    let averageAccessibilityLabel: String
    /// The preceding period's total, such as "€80.00".
    let previousText: String
    /// One sentence: "€12.00 more than the previous period", "€5.00 less than ..." or "Same as ...".
    let changeText: String
    /// The whole change line for VoiceOver.
    let changeAccessibilityLabel: String
    /// Up to five merchants by total, in order.
    let merchantRows: [InsightsRow]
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
    /// The Insights tab's extra lines. Nil where they are not shown (Home's old Overview).
    var extras: InsightsExtrasText?
    var id: String { currency.rawValue }
}
