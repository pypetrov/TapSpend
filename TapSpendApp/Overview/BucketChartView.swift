import Charts
import ExpenseCore
import SwiftUI

/// One currency's bar chart: a bar per day or month of the period, every bar labelled (requirements 14.8, 33.1, 33.2).
/// The model decides the buckets and the words; this view only plots them. When the labels of all bars do not fit
/// the width at the current text size, the chart scrolls sideways instead of skipping labels, and it starts at the
/// bar that holds `now`, or at the last bar of a past period.
///
/// With `onSelect` the chart is also a control (requirements 33.5, 33.6, 33.13): a tap selects one bar, a tap on a
/// second bar selects the range between them, and a tap on a selected bar clears the selection
/// (`ChartSelection.afterTap`). Only taps are taken, so a swipe still scrolls the chart and the list. The owner chose
/// this over hold-and-drag on 2026-12-26, after the Simulator showed a held drag scrolling the chart instead.
/// The chart does not keep the selection: the owner passes it back as `selection`, which only highlights the bars.
struct BucketChartView<Accessory: View>: View {
    let chart: InsightsChart
    /// The moment whose bar is shown first. Injected so the choice is testable.
    let now: Date
    /// The selected bars, highlighted while the others dim. Nil highlights nothing.
    let selection: ChartSelection?
    /// Called with the selection after a tap: one bar, a range, or nil when it is cleared. Nil makes the chart read-only.
    let onSelect: ((ChartSelection?) -> Void)?
    /// Show "Highest €70.00, 4 May" under the chart. The Activity chart leaves it out, so the chart's height never depends on the data.
    let showsPeak: Bool
    /// The element identifier, which UI tests find the chart by.
    let identifier: String?
    /// Shown at the trailing edge of the title line, for example the currency menu.
    private let accessory: () -> Accessory
    /// The narrowest a bar and its label may be: wider for a month name than for a day number, and growing with the
    /// text size, so a label never touches its neighbour.
    @ScaledMetric(relativeTo: .caption) private var dayLabelWidth: CGFloat = 28
    @ScaledMetric(relativeTo: .caption) private var monthLabelWidth: CGFloat = 40
    @State private var tappedDate: Date?

    init(
        chart: InsightsChart, now: Date = .now, selection: ChartSelection? = nil,
        onSelect: ((ChartSelection?) -> Void)? = nil, showsPeak: Bool = true, identifier: String? = nil,
        @ViewBuilder accessory: @escaping () -> Accessory
    ) {
        self.chart = chart
        self.now = now
        self.selection = selection
        self.onSelect = onSelect
        self.showsPeak = showsPeak
        self.identifier = identifier
        self.accessory = accessory
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(verbatim: chart.titleText)
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                accessory()
            }
            GeometryReader { geometry in
                plot(fitting: barsFitting(width: geometry.size.width))
            }
            .frame(height: 140)
            .accessibilityLabel(chart.accessibilityLabel)
            .accessibilityIdentifier((identifier ?? defaultIdentifier) + ".plot")
            if showsPeak, let peak = chart.peakText {
                Text(verbatim: peak)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
        }
        // A real container, so the identifier is kept.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(identifier ?? defaultIdentifier)
    }

    private var defaultIdentifier: String { "insights.chart.\(chart.currency.rawValue)" }

    @ViewBuilder
    private func plot(fitting: Int) -> some View {
        let scrolls = fitting < chart.points.count
        let base = Chart(chart.points) { point in
            BarMark(
                x: .value("insights.chart.axis.date", point.start, unit: chart.unit),
                y: .value("insights.chart.axis.amount", point.plotValue)
            )
            .foregroundStyle(.tint)
            .opacity(opacity(of: point))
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
        if let onSelect {
            base
                .chartXSelection(value: $tappedDate)
                .chartGesture { proxy in
                    // Taps only: a drag is left to the chart's and the list's scrolling.
                    SpatialTapGesture().onEnded { proxy.selectXValue(at: $0.location.x) }
                }
                .onChange(of: tappedDate) { _, date in
                    guard let date, let bar = barIndex(at: date) else { return }
                    tappedDate = nil
                    onSelect(ChartSelection.afterTap(on: bar, current: selection))
                }
                // The same choices for assistive technologies, without a gesture (requirement 33.13).
                .accessibilityAction(named: Text("chart.action.show")) {
                    onSelect(chart.focusIndex(now: now).map { ChartSelection(bucket: $0) })
                }
                .accessibilityAction(named: Text("chart.action.extend")) {
                    guard let selection, selection.lastBucket + 1 < chart.points.count else { return }
                    onSelect(ChartSelection(from: selection.firstBucket, to: selection.lastBucket + 1))
                }
                .accessibilityAction(named: Text("chart.action.clear")) { onSelect(nil) }
        } else {
            base
        }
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

    /// The bar that holds a touched date: the last one that starts at or before it, the first bar for a date before the chart.
    private func barIndex(at date: Date) -> Int? {
        guard !chart.points.isEmpty else { return nil }
        return chart.points.lastIndex { $0.start <= date } ?? 0
    }

    /// Selected bars at full strength and the others dimmed; everything at full strength with no selection.
    private func opacity(of point: InsightsChart.Point) -> Double {
        guard let selection, let index = chart.points.firstIndex(where: { $0.id == point.id }) else { return 1 }
        return (selection.firstBucket...selection.lastBucket).contains(index) ? 1 : 0.3
    }

    private var axisLabelStyle: Date.FormatStyle {
        chart.unit == .day ? .dateTime.day() : .dateTime.month(.abbreviated)
    }
}

extension BucketChartView where Accessory == EmptyView {
    /// A read-only chart or one with no accessory beside its title.
    init(
        chart: InsightsChart, now: Date = .now, selection: ChartSelection? = nil,
        onSelect: ((ChartSelection?) -> Void)? = nil, showsPeak: Bool = true, identifier: String? = nil
    ) {
        self.init(chart: chart, now: now, selection: selection, onSelect: onSelect, showsPeak: showsPeak,
                  identifier: identifier, accessory: { EmptyView() })
    }
}
