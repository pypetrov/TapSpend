import SwiftUI
/// The matching expenses grouped by day, newest first (requirements 14.9 and 14.10). Selecting a row
/// hands its route to `onSelect`. Lazy, so a long period builds only the days near the screen.
struct InsightsHistoryView: View {
    let days: [HistoryDay]
    let onSelect: @MainActor (AppRoute) -> Void
    var body: some View {
        LazyVStack(alignment: .leading, spacing: 16) {
            SectionTitle("insights.history.title")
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
                .textRole(.controlLabel, level: .secondary)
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
/// One expense: the category icon, then the merchant as the Row_Title with its category and card as details, and
/// the amount with its time at the trailing edge (37.8). Stacked at accessibility text sizes. One accessibility element.
struct HistoryRowView: View {
    let row: HistoryRow
    @Environment(\.dynamicTypeSize) private var typeSize
    var body: some View {
        let stacked = typeSize.isAccessibilitySize
        let layout = stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
        layout {
            CategoryIconView(symbolName: row.categorySymbolName, colorToken: row.categoryColorToken)
            VStack(alignment: .leading, spacing: 3) {
                PaymentMerchantText(presentation: row.presentation)
                Text(verbatim: row.categoryTitle).textRole(.rowDetail)
                CardLabelView(card: row.presentation.card, placeholder: row.text.card, colorToken: row.cardColorToken)
            }
            if !stacked { Spacer(minLength: 8) }
            VStack(alignment: stacked ? .leading : .trailing, spacing: 3) {
                PaymentAmountText(presentation: row.presentation)
                Text(verbatim: row.timeText).textRole(.rowMeta)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 6)
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(row.accessibilityLabel)
    }
}
