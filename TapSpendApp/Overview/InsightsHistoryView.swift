import SwiftUI
/// The matching expenses grouped by day, newest first (requirements 14.9 and 14.10). Selecting a row
/// hands its route to `onSelect`. Lazy, so a long period builds only the days near the screen.
struct InsightsHistoryView: View {
    let days: [HistoryDay]
    let onSelect: @MainActor (AppRoute) -> Void
    var body: some View {
        LazyVStack(alignment: .leading, spacing: 16) {
            Text("insights.history.title")
                .font(.title2.bold())
                .accessibilityAddTraits(.isHeader)
            ForEach(days) { day in
                HistoryDayView(day: day, onSelect: onSelect)
            }
        }
    }
}
/// One day: its heading, then its rows with a thin line between them.
private struct HistoryDayView: View {
    let day: HistoryDay
    let onSelect: @MainActor (AppRoute) -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: day.title)
                .font(.headline)
                .padding(.bottom, 4)
                .accessibilityAddTraits(.isHeader)
            ForEach(day.rows) { row in
                if row.id != day.rows.first?.id { Divider() }
                Button { onSelect(row.route) } label: { HistoryRowView(row: row) }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier(row.identifier)
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial, in: .rect(cornerRadius: 16))
        // A real container, so the rows inside keep their identifiers.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(day.identifier)
    }
}
/// One expense: amount and time, merchant, category and card. A single accessibility element.
private struct HistoryRowView: View {
    let row: HistoryRow
    @Environment(\.dynamicTypeSize) private var typeSize
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            headline
            PaymentMerchantText(presentation: row.presentation)
            HStack(spacing: 8) {
                CategoryIconView(symbolName: row.categorySymbolName, colorToken: row.categoryColorToken, baseSize: 22)
                Text(verbatim: row.categoryTitle)
            }
            .font(.subheadline)
            CardLabelView(card: row.presentation.card, placeholder: row.text.card, colorToken: row.cardColorToken)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 8)
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(row.accessibilityLabel)
    }
    /// Amount and time side by side, or stacked at accessibility text sizes, where the amount needs the full width.
    private var headline: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
        return layout {
            PaymentAmountText(presentation: row.presentation)
            if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
            Text(verbatim: row.timeText)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }
}
