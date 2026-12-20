import ExpenseCore
import Foundation
/// One expense in the grouped history, with everything already written as text. The views only lay it out.
struct HistoryRow: Identifiable, Equatable {
    let id: UUID
    /// The accessibility identifier, `history.row.<uuid>`.
    let identifier: String
    /// The amount (or "needs review"), merchant and card as the picker and the Pending Inbox word them.
    let presentation: CapturePresentation
    let categoryTitle: String
    /// The category's symbol and color token, or the Uncategorized tray for a payment that is not filed yet.
    let categorySymbolName: String
    let categoryColorToken: String
    /// The linked card's color token, or nil when the expense has no card or the card no longer exists.
    let cardColorToken: String?
    let timeText: String
    /// Where selecting the row goes: the editor for a filed expense (requirement 14.10), the category
    /// picker for a payment that still needs a category, as in the Pending Inbox (requirement 11.3).
    let route: AppRoute
    /// The whole row for VoiceOver, such as "€30.00, Insights fixture, Groceries, Revolut Visa, 9:41 AM".
    let accessibilityLabel: String
    /// The localized words for what was not captured, such as "Amount needs review".
    var text: CaptureText { CaptureText(presentation) }
}
/// One day of the history. Days come newest first, and so do the rows inside a day.
struct HistoryDay: Identifiable, Equatable {
    /// `yyyy-mm-dd` in the filter's calendar.
    let id: String
    /// The accessibility identifier, `history.day.<yyyy-mm-dd>`.
    let identifier: String
    /// The day as a heading, such as "Monday, 4 May".
    let title: String
    let rows: [HistoryRow]
}
