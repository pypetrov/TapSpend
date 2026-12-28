import SwiftUI
/// One payment in the Pending Inbox: the merchant as the Row_Title with the card below it, and the amount with
/// how long ago it was paid at the trailing edge, as in the Activity rows (37.8). What was not captured is named,
/// never left blank. Stacked at accessibility text sizes. VoiceOver reads the row as one element.
struct PendingRowView: View {
    let row: PendingRow
    @Environment(\.dynamicTypeSize) private var typeSize
    var body: some View {
        let stacked = typeSize.isAccessibilitySize
        let layout = stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
        layout {
            VStack(alignment: .leading, spacing: 3) {
                PaymentMerchantText(presentation: row.presentation)
                CardLabelView(card: row.presentation.card, placeholder: row.text.card, colorToken: row.cardColorToken)
            }
            if !stacked { Spacer(minLength: 8) }
            VStack(alignment: stacked ? .leading : .trailing, spacing: 3) {
                PaymentAmountText(presentation: row.presentation)
                Text(row.date, format: .relative(presentation: .numeric, unitsStyle: .abbreviated))
                    .textRole(.rowMeta)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}
