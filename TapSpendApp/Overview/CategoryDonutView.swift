import Charts
import SwiftUI

/// One currency's category breakdown as a donut in the category colors (requirements 33.11 to 33.13). A tap on a
/// sector selects it: the sector stands out, the centre names the category with its total and share, and Show
/// payments opens its payments. A tap on the selected sector clears it. The exact rows stay below the donut, so
/// the donut only adds a picture of the same numbers.
struct CategoryDonutView: View {
    let sectionID: String
    /// The category rows, largest first, each with its plot value.
    let rows: [InsightsRow]
    /// Opens the payments of a category. Nil hides Show payments.
    var onShowPayments: ((InsightsRow) -> Void)?
    @State private var selectedID: String?
    @ScaledMetric(relativeTo: .body) private var height: CGFloat = 200

    var body: some View {
        VStack(spacing: 8) {
            Chart(plotted) { row in
                SectorMark(
                    angle: .value("insights.donut.axis.amount", row.plotValue ?? 0),
                    innerRadius: .ratio(0.62),
                    outerRadius: .ratio(row.id == selectedID ? 1 : 0.92),
                    angularInset: 1.5
                )
                .cornerRadius(3)
                .foregroundStyle(color(of: row))
                .opacity(selectedID == nil || row.id == selectedID ? 1 : 0.35)
                .accessibilityLabel(Text(verbatim: row.accessibilityLabel))
            }
            .chartLegend(.hidden)
            // Taps only, as on the bar chart: Swift Charts' angle selection does not take a quick tap inside a scroll view.
            .chartOverlay { _ in
                GeometryReader { geometry in
                    Color.clear.contentShape(.rect).onTapGesture { location in
                        guard let value = Self.donutValue(at: location, in: geometry.size, total: total) else { return }
                        let tapped = row(at: value)?.id
                        selectedID = tapped == selectedID ? nil : tapped
                    }
                }
            }
            .chartBackground { proxy in
                GeometryReader { geometry in
                    if let frame = proxy.plotFrame.map({ geometry[$0] }) {
                        centre.frame(width: frame.width * 0.55).position(x: frame.midX, y: frame.midY)
                    }
                }
            }
            .frame(height: height)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("insights.donut.\(sectionID)")
            // Selecting without a gesture (requirement 33.13): step through the categories, or clear.
            .accessibilityAction(named: Text("insights.donut.action.next")) { selectNext() }
            .accessibilityAction(named: Text("chart.action.clear")) { selectedID = nil }
            if let selected, let onShowPayments {
                Button("chart.action.show") { onShowPayments(selected) }
                    .buttonStyle(.bordered)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("insights.donut.\(sectionID).show")
            }
        }
        .onChange(of: rows) { _, rows in
            // A category that no longer has spending cannot stay selected.
            if let selectedID, !rows.contains(where: { $0.id == selectedID }) { self.selectedID = nil }
        }
    }

    /// The rows with spending: a zero-total category would be a sector of no size.
    private var plotted: [InsightsRow] { rows.filter { ($0.plotValue ?? 0) > 0 } }
    private var total: Double { plotted.reduce(0) { $0 + ($1.plotValue ?? 0) } }
    private var selected: InsightsRow? { selectedID.flatMap { id in plotted.first { $0.id == id } } }

    /// The selected category's name, total and share, or nothing while no sector is selected.
    @ViewBuilder
    private var centre: some View {
        if let selected {
            VStack(spacing: 2) {
                Text(verbatim: selected.title).font(.subheadline.weight(.semibold))
                Text(verbatim: selected.amountText).font(.headline.monospacedDigit())
                if let share = selected.shareText {
                    Text(verbatim: share).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                }
            }
            .multilineTextAlignment(.center)
            .lineLimit(2)
            .minimumScaleFactor(0.5)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("insights.donut.\(sectionID).centre")
        }
    }

    /// The value along the donut, from 0 at 12 o'clock clockwise to `total`, at a tap in a plot of `size`. Nil for a
    /// tap in the hole or outside the ring. The donut is the largest circle centred in the plot.
    nonisolated static func donutValue(at location: CGPoint, in size: CGSize, total: Double, innerRatio: Double = 0.62) -> Double? {
        let radius = min(size.width, size.height) / 2
        let dx = location.x - size.width / 2, dy = location.y - size.height / 2
        let distance = (dx * dx + dy * dy).squareRoot()
        guard total > 0, radius > 0, distance >= radius * innerRatio * 0.9, distance <= radius else { return nil }
        // atan2(dx, -dy) is 0 at 12 o'clock and grows clockwise on screen, where y points down.
        var angle = atan2(dx, -dy)
        if angle < 0 { angle += 2 * .pi }
        return angle / (2 * .pi) * total
    }

    /// The row whose sector holds `value`, counted along the plotted values in order.
    private func row(at value: Double) -> InsightsRow? {
        var running = 0.0
        for row in plotted {
            running += row.plotValue ?? 0
            if value <= running { return row }
        }
        return plotted.last
    }

    private func selectNext() {
        guard !plotted.isEmpty else { return }
        let index = selectedID.flatMap { id in plotted.firstIndex { $0.id == id } }.map { $0 + 1 } ?? 0
        selectedID = plotted[index % plotted.count].id
    }

    private func color(of row: InsightsRow) -> Color {
        if case .category(_, let token) = row.icon { return CategoryStyle.color(for: token) }
        return .gray
    }
}
