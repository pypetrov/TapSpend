import Charts
import ExpenseCore
import SwiftUI

/// One currency's bar chart: a bar per day or month of the period, every bar labelled (requirements 14.8, 33.1, 33.2).
/// The model decides the buckets and the words; this view only plots them. When the labels of all bars do not fit
/// the width at the current text size, the chart scrolls sideways instead of skipping labels, and it starts at the
/// bar that holds `now`, or at the last bar of a past period.
///
/// With `onSelect` the chart is also a control (requirements 33.5, 33.6, 33.13): a tap selects one bar, a touch held
/// for 0.3 s and then dragged selects the range of bars it crosses, and a plain swipe still scrolls the chart. The
/// chart does not keep the selection: the owner passes it back as `selection`, which only highlights the bars.
struct BucketChartView<Accessory: View>: View {
    let chart: InsightsChart
    /// The moment whose bar is shown first. Injected so the choice is testable.
    let now: Date
    /// The selected bars, highlighted while the others dim. Nil highlights nothing.
    let selection: ChartSelection?
    /// Called with a tapped bar, a held-and-dragged range, or nil when the selection is cleared. Nil makes the chart read-only.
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
    @State private var draggedRange: ClosedRange<Date>?
    /// True from the moment a hold is recognized until the finger lifts. The chart does not scroll meanwhile, so the drag selects.
    @State private var isHolding = false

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
        .chartScrollableAxes(scrolls && !isHolding ? .horizontal : [])
        // The visible length is in seconds on a date axis; a month is taken at its average length.
        .chartXVisibleDomain(length: Double(max(fitting, 1)) * secondsPerBar)
        .chartScrollPosition(initialX: initialScrollStart(fitting: fitting))
        if let onSelect {
            base
                .chartXSelection(value: $tappedDate)
                .chartXSelection(range: $draggedRange)
                .chartGesture { proxy in
                    // A tap is one bar. A touch held for 0.3 s and then dragged is a range, so a plain swipe is left to scroll.
                    SpatialTapGesture()
                        .onEnded { proxy.selectXValue(at: $0.location.x) }
                        .exclusively(before: LongPressGesture(minimumDuration: 0.3)
                            .sequenced(before: DragGesture(minimumDistance: 0))
                            .onChanged { state in
                                guard case .second(true, let drag) = state else { return }
                                isHolding = true
                                if let drag { proxy.selectXRange(from: drag.startLocation.x, to: drag.location.x) }
                            }
                            .onEnded { _ in isHolding = false })
                }
                .onChange(of: tappedDate) { _, date in
                    guard let date, let bar = barIndex(at: date) else { return }
                    tappedDate = nil
                    // Tapping the only selected bar again clears the selection (requirement 33.8).
                    let tapped = ChartSelection(bucket: bar)
                    onSelect(tapped == selection ? nil : tapped)
                }
                .onChange(of: draggedRange) { _, range in
                    guard let range, let first = barIndex(at: range.lowerBound), let last = barIndex(at: range.upperBound) else { return }
                    draggedRange = nil
                    onSelect(ChartSelection(from: first, to: last))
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
