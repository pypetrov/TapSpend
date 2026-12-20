import SwiftUI
/// One payment in the Pending Inbox: the amount and date on the first line, then the merchant and
/// the card. What was not captured is named, never left blank. VoiceOver reads the row as one element.
struct PendingRowView: View {
    let row: PendingRow
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                PaymentAmountText(presentation: row.presentation)
                Spacer(minLength: 12)
                Text(row.date, format: .relative(presentation: .numeric, unitsStyle: .abbreviated))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            PaymentMerchantText(presentation: row.presentation)
            CardLabelView(card: row.presentation.card, placeholder: row.text.card, colorToken: row.cardColorToken)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}
