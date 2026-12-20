import ExpenseCore
import SwiftUI
/// A payment's amount as the lists show it: the formatted amount, or "Amount needs review" in secondary color.
struct PaymentAmountText: View {
    let presentation: CapturePresentation
    var body: some View {
        let text = CaptureText(presentation)
        switch presentation.amount {
        case .formatted:
            Text(verbatim: text.amount)
                .font(.title3.weight(.semibold))
                .monospacedDigit()
        case .needsReview:
            Text(verbatim: text.amount)
                .font(.title3.weight(.semibold))
                .foregroundStyle(.secondary)
        }
    }
}
/// A payment's merchant as the lists show it: the name, or "Unknown merchant" in secondary color.
struct PaymentMerchantText: View {
    let presentation: CapturePresentation
    var body: some View {
        let text = CaptureText(presentation)
        switch presentation.merchant {
        case .named: Text(verbatim: text.merchant)
        case .unknown: Text(verbatim: text.merchant).foregroundStyle(.secondary)
        }
    }
}
