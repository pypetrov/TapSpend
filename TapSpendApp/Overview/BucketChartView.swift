import Charts
import SwiftUI

/// One currency's bar chart: a bar per day or month of the period, every bar labelled (requirements 14.8, 33.1, 33.2).
/// The model decides the buckets and the words; this view only plots them. When the labels of all bars do not fit
/// the width at the current text size, the chart scrolls sideways instead of skipping labels, and it starts at the
/// bar that holds `now`, or at the last bar of a past period.
struct BucketChartView: View {
    let chart: InsightsChart
    /// The moment whose bar is shown first. Injected so the choice is testable.
    var now: Date = .now
    /// The narrowest a bar and its label may be: wider for a month name than for a day number, and growing with the
    /// text size, so a label never touches its neighbour.
    @ScaledMetric(relativeTo: .caption) private var dayLabelWidth: CGFloat = 28
    @ScaledMetric(relativeTo: .caption) private var monthLabelWidth: CGFloat = 40

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: chart.titleText)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            GeometryReader { geometry in
                plot(fitting: barsFitting(width: geometry.size.width))
            }
            .frame(height: 140)
            .accessibilityLabel(chart.accessibilityLabel)
            if let peak = chart.peakText {
                Text(verbatim: peak)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
        }
        // A real container, so the identifier is kept.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("insights.chart.\(chart.currency.rawValue)")
    }

    private func plot(fitting: Int) -> some View {
        let scrolls = fitting < chart.points.count
        return Chart(chart.points) { point in
            BarMark(
                x: .value("insights.chart.axis.date", point.start, unit: chart.unit),
                y: .value("insights.chart.axis.amount", point.plotValue)
            )
            .foregroundStyle(.tint)
            // Each bar reads as its day or month and the exactly formatted amount.
            .accessibilityLabel(Text(verbatim: point.label))
            .accessibilityValue(Text(verbatim: point.amountText))
        }
        // No numbers on the y axis: the amounts are written from exact values, in the caption below.
        .chartYAxis(.hidden)
        .chartXAxis {
            // One mark per bucket, so every bar has its label.
            AxisMarks(values: .stride(by: chart.unit)) { _ in
                AxisTick()
                AxisValueLabel(format: axisLabelStyle, centered: true)
            }
        }
        .chartScrollableAxes(scrolls ? .horizontal : [])
        // The visible length is in seconds on a date axis; a month is taken at its average length.
        .chartXVisibleDomain(length: Double(max(fitting, 1)) * secondsPerBar)
        .chartScrollPosition(initialX: initialScrollStart(fitting: fitting))
    }

    /// How many whole bars, each with its label, fit in `width`.
    private func barsFitting(width: CGFloat) -> Int {
        let barWidth = chart.unit == .day ? dayLabelWidth : monthLabelWidth
        return max(Int(width / barWidth), 1)
    }

    private var secondsPerBar: Double {
        chart.unit == .day ? 86_400 : 86_400 * 365.25 / 12
    }

    /// The start that makes the focused bar the rightmost one shown, never before the first bar.
    private func initialScrollStart(fitting: Int) -> Date {
        guard let focus = chart.focusIndex(now: now) else { return now }
        return chart.points[max(focus - (fitting - 1), 0)].start
    }

    private var axisLabelStyle: Date.FormatStyle {
        chart.unit == .day ? .dateTime.day() : .dateTime.month(.abbreviated)
    }
}
