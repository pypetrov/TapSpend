import Charts
import SwiftUI
/// One currency's bar chart: a bar per day or month of the period (requirement 14.8). The model decides
/// the buckets and the words; this view only plots them.
struct InsightsChartView: View {
    let chart: InsightsChart
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: chart.titleText)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            Chart(chart.points) { point in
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
                AxisMarks(values: .automatic(desiredCount: 5)) { _ in
                    AxisTick()
                    AxisValueLabel(format: axisLabelStyle)
                }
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
    private var axisLabelStyle: Date.FormatStyle {
        chart.unit == .day ? .dateTime.day() : .dateTime.month(.abbreviated)
    }
}
