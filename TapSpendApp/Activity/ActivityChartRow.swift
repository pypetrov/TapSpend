import ExpenseCore
import SwiftUI

/// The Activity chart, the list's first row (requirements 33.3, 33.4 and 33.14): the chart with the plotted-currency
/// menu beside its title, and under it the Selection_Chip, or a hint while nothing is selected. Both lines take
/// the same room whatever the state, so selecting, clearing or switching currency never moves the rows below.
struct ActivityChartRow: View {
    let model: ActivityModel
    @State private var now = Date.now

    var body: some View {
        if let chart = model.chart {
            VStack(alignment: .leading, spacing: 8) {
                BucketChartView(
                    chart: chart, now: now, selection: model.chartSelection, onSelect: { model.select($0) },
                    showsPeak: false, identifier: "activity.chart",
                    accessory: { currencyMenu(for: chart) })
                chipLine
            }
            .padding(.vertical, 4)
        }
    }

    /// The plotted currency, as a menu when the payments use several (requirement 33.4) and as plain text otherwise,
    /// so the title line has the same height in both cases.
    @ViewBuilder
    private func currencyMenu(for chart: InsightsChart) -> some View {
        if model.chartCurrencies.count > 1 {
            Menu {
                Picker("activity.chart.currency", selection: Binding(get: { chart.currency }, set: { model.plot($0) })) {
                    ForEach(model.chartCurrencies, id: \.self) { Text(verbatim: $0.rawValue).tag($0) }
                }
            } label: {
                Label(chart.currency.rawValue, systemImage: "chevron.up.chevron.down")
                    .labelStyle(.titleAndIcon)
                    .font(.subheadline)
                    .frame(minHeight: 44)
            }
            .accessibilityLabel(Text("activity.chart.currency"))
            .accessibilityValue(Text(verbatim: chart.currency.rawValue))
            .accessibilityIdentifier("activity.chart.currency")
        } else {
            Text(verbatim: chart.currency.rawValue)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .frame(minHeight: 44)
        }
    }

    private var chipLine: some View {
        HStack(alignment: .top, spacing: 8) {
            if let chip = model.selectionChip {
                Text(verbatim: chip.text)
                    .font(.subheadline)
                    .lineLimit(2, reservesSpace: true)
                    .accessibilityIdentifier("activity.chart.chip")
                Spacer(minLength: 0)
                Button { model.select(nil) } label: {
                    Image(systemName: "xmark.circle.fill").frame(minWidth: 44, minHeight: 44)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .accessibilityLabel(Text("activity.chart.clear"))
                .accessibilityIdentifier("activity.chart.clear")
            } else {
                Text("activity.chart.hint")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2, reservesSpace: true)
                Spacer(minLength: 0)
                // Keeps the line as tall as with the clear button.
                Color.clear.frame(width: 44, height: 44)
            }
        }
    }
}
