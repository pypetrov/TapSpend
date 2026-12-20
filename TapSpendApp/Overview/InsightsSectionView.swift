import SwiftUI

/// One currency: its total and expense count, then the category and card breakdowns.
struct InsightsSectionView: View {
    let section: InsightsSection

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: section.currency.rawValue)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                Text(verbatim: section.totalText)
                    .font(.largeTitle.bold())
                    .minimumScaleFactor(0.6)
                Text(verbatim: section.countText)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            // The currency, total and count read as one element.
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(section.totalAccessibilityLabel)
            .accessibilityIdentifier("insights.total.\(section.id)")
            InsightsChartView(chart: section.chart)
            InsightsBreakdownView(title: "insights.byCategory.title", rows: section.categoryRows)
            InsightsBreakdownView(title: "insights.byCard.title", rows: section.cardRows)
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial, in: .rect(cornerRadius: 16))
        // A real container, so the total and rows inside keep their identifiers.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("insights.section.\(section.id)")
    }
}

/// A titled list of breakdown rows, in the order the model gives.
private struct InsightsBreakdownView: View {
    let title: LocalizedStringKey
    let rows: [InsightsRow]
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            ForEach(rows) { row in
                // Stacked rows run together at accessibility text sizes, so a thin line separates them.
                if typeSize.isAccessibilitySize, row.id != rows.first?.id { Divider() }
                InsightsRowView(row: row)
            }
        }
    }
}

/// One category or card line. A single accessibility element with the full label.
private struct InsightsRowView: View {
    let row: InsightsRow
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        layout {
            HStack(spacing: 12) {
                icon
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: row.title)
                    Text(verbatim: row.countText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            if !typeSize.isAccessibilitySize { Spacer(minLength: 8) }
            VStack(alignment: typeSize.isAccessibilitySize ? .leading : .trailing, spacing: 2) {
                Text(verbatim: row.amountText)
                    .font(.body.monospacedDigit())
                if let share = row.shareText {
                    Text(verbatim: share)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(row.accessibilityLabel)
        .accessibilityIdentifier(row.identifier)
    }

    /// Side by side normally; stacked at accessibility text sizes, where the amount needs the full width.
    private var layout: AnyLayout {
        typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(spacing: 8))
    }

    @ViewBuilder
    private var icon: some View {
        switch row.icon {
        case .category(let symbolName, let colorToken):
            CategoryIconView(symbolName: symbolName, colorToken: colorToken)
        case .card(let colorToken):
            CategoryIconView(symbolName: CardStyle.symbolName, colorToken: colorToken)
        }
    }
}
