import ExpenseCore
import Foundation
/// One currency's spending over the period, ready to plot: one point per day or month, empty ones
/// included (requirement 14.8). The granularity is the snapshot's own, so the chart and the aggregator
/// always agree on it.
struct InsightsChart: Equatable {
    struct Point: Equatable, Identifiable {
        /// Start of the day or month, in the filter's calendar.
        let start: Date
        /// The bucket's total as a `Double`. It only positions the bar: every number a person reads comes
        /// from `amountText`, which is formatted from the exact `Decimal`.
        let plotValue: Double
        let amountText: String
        /// The bucket named for VoiceOver and the caption, such as "4 May" or "May 2026".
        let label: String
        var id: Date { start }
    }
    let currency: CurrencyCode
    let granularity: ChartGranularity
    /// "Daily spending" or "Monthly spending".
    let titleText: String
    let points: [Point]
    /// The highest bucket in words, such as "Highest €30.00, 4 May". Nil when no bucket has any spending.
    let peakText: String?
    /// The whole chart for VoiceOver, such as "Daily spending, EUR, Highest €30.00, 4 May".
    let accessibilityLabel: String
    /// The unit one bar spans, for the plot's x axis.
    var unit: Calendar.Component { granularity == .day ? .day : .month }
}
