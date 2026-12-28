import Charts
import SwiftUI

/// One currency's Spending_Pace_Section (requirement 32): spent so far, the projection and the previous total, the
/// same-point comparison, and the cumulative chart. The model decides the numbers and the words.
struct SpendingPaceView: View {
    let sectionID: String
    let pace: InsightsPaceText

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle("insights.pace.title")
            // Labels above their figures, then the two comparisons as badges (37.4, 37.6).
            VStack(alignment: .leading, spacing: 10) {
                FigureGroup {
                    FigureView(figure: pace.spent)
                    FigureView(figure: pace.projection)
                }
                FigureView(figure: pace.previous, valueRole: .rowAmount)
                ChangeBadge(change: pace.projectionChange)
                ChangeBadge(change: pace.samePoint)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(pace.accessibilityLabel)
            .accessibilityIdentifier("insights.pace.\(sectionID)")
            PaceChartView(sectionID: sectionID, chart: pace.chart)
        }
    }
}

/// The running totals of the selected period (solid), the preceding period (dashed) and the projection (dotted),
/// by day of the period (32.10). Its axis follows the bar chart's rule: every label shown, and sideways scrolling
/// when they do not fit (32.14). A tap reads a day out under the chart; a tap on that day again clears it (32.11).
private struct PaceChartView: View {
    let sectionID: String
    let chart: PaceChart
    @ScaledMetric(relativeTo: .caption) private var dayLabelWidth: CGFloat = 28
    @ScaledMetric(relativeTo: .caption) private var monthLabelWidth: CGFloat = 40
    /// Where the tap landed on the day axis; rounded to the day whose slot it is in.
    @State private var tappedDay: Double?
    @State private var shownDay: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            GeometryReader { geometry in
                plot(visibleDays: visibleDays(width: geometry.size.width))
            }
            .frame(height: 150)
            .accessibilityIdentifier("insights.pace.\(sectionID).chart")
            legend
            // The hint until a day is tapped, then that day's readout with its amounts in bold (37.10, 37.13).
            Group {
                if let shownDay {
                    Text(chart.readouts[shownDay - 1]).textRole(.body)
                } else {
                    Text("insights.pace.hint").textRole(.hint)
                }
            }
                .lineLimit(3, reservesSpace: true)
                .accessibilityIdentifier("insights.pace.\(sectionID).readout")
        }
    }

    private func plot(visibleDays: Int) -> some View {
        Chart {
            ForEach(chart.previous) { point in
                LineMark(x: .value("insights.pace.axis.day", Double(point.dayIndex)), y: .value("insights.pace.axis.amount", point.plotValue),
                         series: .value("insights.pace.series", "previous"))
                    .lineStyle(StrokeStyle(lineWidth: 2, dash: [6, 4]))
                    .foregroundStyle(.secondary)
                    .accessibilityLabel(Text(verbatim: chart.dayLabels[point.dayIndex - 1]))
                    .accessibilityValue(Text(verbatim: chart.spokenReadout(day: point.dayIndex)))
            }
            ForEach(chart.projection) { point in
                LineMark(x: .value("insights.pace.axis.day", Double(point.dayIndex)), y: .value("insights.pace.axis.amount", point.plotValue),
                         series: .value("insights.pace.series", "projection"))
                    .lineStyle(StrokeStyle(lineWidth: 2, dash: [1, 4]))
                    .foregroundStyle(.tint)
            }
            ForEach(chart.current) { point in
                LineMark(x: .value("insights.pace.axis.day", Double(point.dayIndex)), y: .value("insights.pace.axis.amount", point.plotValue),
                         series: .value("insights.pace.series", "current"))
                    .lineStyle(StrokeStyle(lineWidth: 3))
                    .foregroundStyle(.tint)
                    .accessibilityLabel(Text(verbatim: chart.dayLabels[point.dayIndex - 1]))
                    .accessibilityValue(Text(verbatim: chart.spokenReadout(day: point.dayIndex)))
            }
            if let shownDay {
                RuleMark(x: .value("insights.pace.axis.day", Double(shownDay)))
                    .foregroundStyle(.secondary)
            }
        }
        // Each day owns a slot from half a day before its point to half a day after, like a bar, so the first and
        // last labels are whole and a tap anywhere in a slot means that day.
        .chartXScale(domain: 0.5...(Double(chart.periodDays) + 0.5))
        .chartYAxis(.hidden)
        .chartLegend(.hidden)
        .chartXAxis {
            // A mark on each labelled slot's start, plus one closing the last slot, with the label centred between
            // a mark and the next, as on the bar charts. A label anchored on the day's point started at the tick
            // instead, so the first and last were cut at the edges.
            AxisMarks(values: axisBoundaries) { value in
                AxisTick()
                AxisValueLabel(centered: true) {
                    if let position = value.as(Double.self),
                       let label = chart.axisLabels.first(where: { $0.dayIndex == Int((position + 0.5).rounded()) }) {
                        Text(verbatim: label.text).textRole(.chartLabel)
                    }
                }
            }
        }
        .chartScrollableAxes(visibleDays < chart.periodDays ? .horizontal : [])
        .chartXVisibleDomain(length: Double(max(visibleDays, 1)))
        // The rightmost slot shown first is today's.
        .chartScrollPosition(initialX: max(Double(chart.todayIndex - visibleDays) + 0.5, 0.5))
        .chartXSelection(value: $tappedDay)
        .chartGesture { proxy in
            // Taps only, as on the other charts, so a drag still scrolls the chart and the page.
            SpatialTapGesture().onEnded { proxy.selectXValue(at: $0.location.x) }
        }
        .onChange(of: tappedDay) { _, position in
            guard let position else { return }
            tappedDay = nil
            let clamped = min(max(Int(position.rounded()), 1), chart.periodDays)
            shownDay = clamped == shownDay ? nil : clamped
        }
        // A day can be read out without a gesture too (requirement 33.13).
        .accessibilityAction(named: Text("insights.pace.action.next")) {
            shownDay = shownDay.map { $0 % chart.periodDays + 1 } ?? chart.todayIndex
        }
        .accessibilityAction(named: Text("chart.action.clear")) { shownDay = nil }
    }

    /// Where each labelled slot starts, half a day before its point, and where the period's last slot ends.
    private var axisBoundaries: [Double] {
        chart.axisLabels.map { Double($0.dayIndex) - 0.5 } + [Double(chart.periodDays) + 0.5]
    }

    /// How many days fit with their labels: a day label per day, or a month label per month of about 30.4 days.
    private func visibleDays(width: CGFloat) -> Int {
        if chart.labelsMonths { return max(Int(width / monthLabelWidth), 1) * 365 / 12 }
        return max(Int(width / dayLabelWidth), 1)
    }

    /// What the three lines are, side by side when they fit and stacked at large text sizes.
    private var legend: some View {
        let items = [
            LegendEntry(key: "insights.pace.series.current", dash: [], width: 3, isTinted: true),
            LegendEntry(key: "insights.pace.series.previous", dash: [6, 4], width: 2, isTinted: false),
            LegendEntry(key: "insights.pace.series.projection", dash: [1, 4], width: 2, isTinted: true),
        ]
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { ForEach(items) { LegendItem(entry: $0) } }
            VStack(alignment: .leading, spacing: 4) { ForEach(items) { LegendItem(entry: $0) } }
        }
        .textRole(.chartLabel)
        .accessibilityHidden(true)
    }
}

/// One line of the legend: the series' name and stroke. Plain data, so its `Identifiable` conformance is not
/// tied to the main actor the way a view's would be.
private struct LegendEntry: Identifiable {
    let key: LocalizedStringKey
    let dash: [CGFloat]
    let width: CGFloat
    /// The selected period's lines use the tint, like the chart; the preceding period's is grey.
    let isTinted: Bool
    var id: String { "\(dash)\(width)" }
}

/// A short line in the style of one series, with its name.
private struct LegendItem: View {
    let entry: LegendEntry

    var body: some View {
        HStack(spacing: 4) {
            Path { path in
                path.move(to: CGPoint(x: 0, y: 5))
                path.addLine(to: CGPoint(x: 22, y: 5))
            }
            .stroke(entry.isTinted ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary),
                    style: StrokeStyle(lineWidth: entry.width, dash: entry.dash))
            .frame(width: 22, height: 10)
            Text(entry.key)
        }
    }
}
