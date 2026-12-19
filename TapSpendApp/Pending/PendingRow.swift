import ExpenseCore
import Foundation
/// What one line of the Pending Inbox shows for a payment: amount, merchant and card as the picker
/// and the notification word them, the card's color for its capsule, and the payment date.
struct PendingRow: Identifiable, Equatable, Sendable {
    let id: UUID
    let presentation: CapturePresentation
    /// The linked card's color token, or nil when the payment has no card or the card no longer exists.
    let cardColorToken: String?
    let date: Date
    /// The localized words for the amount, merchant and card, including "Amount needs review",
    /// "Unknown merchant" and "No card" for what was not captured.
    var text: CaptureText { CaptureText(presentation) }
    /// Where selecting the row goes: this payment's category picker (requirement 11.3).
    var route: AppRoute { .categoryPicker(id) }
    init(expense: ExpenseSnapshot, card: CardSnapshot?, formatter: MoneyFormatter = MoneyFormatter()) {
        id = expense.id
        presentation = CapturePresentation(expense: expense, cardName: card?.displayName, formatter: formatter)
        cardColorToken = card?.colorToken
        date = expense.paymentDate
    }
}
