import ExpenseCore
import SwiftUI

/// One currency: its total and expense count, then the category and card breakdowns.
struct InsightsSectionView: View {
    let section: InsightsSection
    /// Opens the payments behind a row, a sector or bars on the Activity tab (requirements 33.10 and 34). Nil makes
    /// the section read-only.
    var onFocus: ((ActivityFocus) -> Void)?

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
            // For a Current_Period the pace section compares with the previous period, so the change line is left
            // out and each comparison appears once (requirements 27.16 and 32.13).
            if let extras = section.extras {
                InsightsExtrasSummaryView(sectionID: section.id, extras: extras, showsChange: section.pace == nil)
            }
            if let pace = section.pace { SpendingPaceView(sectionID: section.id, pace: pace) }
            // A tapped bar opens Activity with that bar selected, where a second tap extends it to a range (33.10).
            BucketChartView(chart: section.chart, onSelect: onFocus.map { open -> (ChartSelection?) -> Void in
                { selection in if let selection { open(ActivityFocus(selection: selection)) } }
            })
            CategoryDonutView(sectionID: section.id, rows: section.categoryRows, onShowPayments: onFocus.map { open -> (InsightsRow) -> Void in
                { row in if let focus = row.focus { open(focus) } }
            })
            InsightsBreakdownView(title: "insights.byCategory.title", rows: section.categoryRows, onFocus: onFocus)
            InsightsBreakdownView(title: "insights.byCard.title", rows: section.cardRows, onFocus: onFocus)
            if let extras = section.extras, !extras.merchantRows.isEmpty {
                InsightsBreakdownView(title: "insights.merchants.title", rows: extras.merchantRows, onFocus: onFocus)
            }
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
    var onFocus: ((ActivityFocus) -> Void)?
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            ForEach(rows) { row in
                // Stacked rows run together at accessibility text sizes, so a thin line separates them.
                if typeSize.isAccessibilitySize, row.id != rows.first?.id { Divider() }
                // A row with payments to show opens them (requirement 34); the Unknown card has none to offer (34.4).
                if let focus = row.focus, let onFocus {
                    Button { onFocus(focus) } label: { InsightsRowView(row: row).contentShape(.rect) }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier(row.identifier)
                } else {
                    InsightsRowView(row: row)
                }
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
        case .merchant:
            CategoryIconView(symbolName: "storefront", colorToken: "gray")
        }
    }
}

/// The average per day and the change from the preceding period, under the total. The change is left out while
/// the pace section shows its own comparison.
private struct InsightsExtrasSummaryView: View {
    let sectionID: String
    let extras: InsightsExtrasText
    let showsChange: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            LabeledContent {
                Text(verbatim: extras.averageText).font(.body.monospacedDigit())
            } label: {
                Text("insights.average.title")
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(extras.averageAccessibilityLabel)
            .accessibilityIdentifier("insights.average.\(sectionID)")
            if showsChange { change }
        }
    }

    private var change: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: extras.changeText)
            Text(verbatim: String(localized: "insights.previous \(extras.previousText)"))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(extras.changeAccessibilityLabel)
        .accessibilityIdentifier("insights.change.\(sectionID)")
    }
}
