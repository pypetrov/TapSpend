import SwiftUI
/// One payment in the Pending Inbox: the amount and date on the first line, then the merchant and
/// the card. What was not captured is named, never left blank. VoiceOver reads the row as one element.
struct PendingRowView: View {
    let row: PendingRow
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                amount
                Spacer(minLength: 12)
                Text(row.date, format: .relative(presentation: .numeric, unitsStyle: .abbreviated))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            merchant
            card
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
    @ViewBuilder
    private var amount: some View {
        switch row.presentation.amount {
        case .formatted(let text):
            Text(verbatim: text)
                .font(.title3.weight(.semibold))
                .monospacedDigit()
        case .needsReview:
            Text(verbatim: row.text.amount)
                .font(.title3.weight(.semibold))
                .foregroundStyle(.secondary)
        }
    }
    @ViewBuilder
    private var merchant: some View {
        switch row.presentation.merchant {
        case .named(let name): Text(verbatim: name)
        case .unknown: Text(verbatim: row.text.merchant).foregroundStyle(.secondary)
        }
    }
    @ViewBuilder
    private var card: some View {
        switch (row.presentation.card, row.cardColorToken) {
        case (.named(let name), let token?):
            Label {
                Text(verbatim: name)
            } icon: {
                Image(systemName: CardStyle.symbolName).foregroundStyle(CategoryStyle.color(for: token))
            }
            .font(.subheadline)
        case (.named(let name), nil):
            Label(name, systemImage: CardStyle.symbolName)
                .font(.subheadline)
        case (.none, _):
            Label(row.text.card, systemImage: CardStyle.symbolName)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }
}
