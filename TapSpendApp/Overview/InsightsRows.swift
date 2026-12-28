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
    /// "Average per day" and the average spending per started day, such as "€4.20".
    let average: FigureText
    /// "Previous period" and the preceding period's total.
    let previous: FigureText
    /// "€12.00 more than the previous period", "€5.00 less than ..." or "Same as ...", as a Change_Badge.
    let change: ChangeText
    /// Up to five merchants by total, in order.
    let merchantRows: [InsightsRow]
}

/// Everything the Overview shows for one currency. Sections of different currencies are never combined.
/// One currency's Spending_Pace_Section (requirement 32), already written as text and plot values.
struct InsightsPaceText: Equatable {
    /// "Spent so far" and its amount.
    let spent: FigureText
    /// "Projected total" and the projection.
    let projection: FigureText
    /// "Previous period" and its total.
    let previous: FigureText
    /// "Projected €60.00 more than the previous period" (32.4), as a Change_Badge.
    let projectionChange: ChangeText
    /// "€5.00 more than at this point of the previous period" (32.12), as a Change_Badge.
    let samePoint: ChangeText
    /// The figures above for VoiceOver, as one element.
    let accessibilityLabel: String
    let chart: PaceChart
}

/// The cumulative chart of one currency (32.10, 32.11, 32.14): running totals by day of the period.
struct PaceChart: Equatable {
    struct Point: Equatable, Identifiable {
        /// 1 is the period's first local day.
        let dayIndex: Int
        /// Only positions the line; the readout's amounts are formatted from the exact `Decimal`.
        let plotValue: Double
        var id: Int { dayIndex }
    }
    /// A labelled day on the x axis: every day up to 31 days, the first day of each month for a year (33.1).
    struct AxisLabel: Equatable {
        let dayIndex: Int
        let text: String
    }
    let current: [Point]
    let previous: [Point]
    /// From today's running total to the projected total on the period's last day.
    let projection: [Point]
    let periodDays: Int
    let todayIndex: Int
    let axisLabels: [AxisLabel]
    /// Day labels or month labels, which decides how wide a label is.
    let labelsMonths: Bool
    /// For each day of the period, in order: its name and what both periods had spent by then (32.11).
    /// Each day's readout, with its amounts in bold.
    let readouts: [AttributedString]
    /// Each day's name for VoiceOver, in order.
    let dayLabels: [String]
    /// A day's readout as plain words, for VoiceOver.
    func spokenReadout(day: Int) -> String { String(readouts[day - 1].characters) }
}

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
    /// The pace of a Current_Period (requirement 32). Nil for other periods, which show the extras' change line instead.
    var pace: InsightsPaceText?
    var id: String { currency.rawValue }
}
