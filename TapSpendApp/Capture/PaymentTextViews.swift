import ExpenseCore
import SwiftUI
/// A payment's amount as the lists show it: the formatted amount in an amount role, or "Amount needs review" as a
/// Status with a warning symbol, so a missing amount never looks like a captured one (37.3, 37.9).
struct PaymentAmountText: View {
    let presentation: CapturePresentation
    var role: TextRole = .rowAmount
    var body: some View {
        let text = CaptureText(presentation)
        switch presentation.amount {
        case .formatted: AmountText(text: text.amount, role: role)
        case .needsReview: StatusLabel(text: text.amount)
        }
    }
}
/// A payment's merchant as the lists show it: the name as the Row_Title, or "Unknown merchant" at the secondary level.
struct PaymentMerchantText: View {
    let presentation: CapturePresentation
    var body: some View {
        let text = CaptureText(presentation)
        switch presentation.merchant {
        case .named: Text(verbatim: text.merchant).textRole(.rowTitle)
        case .unknown: Text(verbatim: text.merchant).textRole(.rowTitle, level: .secondary)
        }
    }
}
