import ExpenseCore
import Foundation
extension InsightsPresenter {
    /// The snapshot's day groups as rows. Their order is the snapshot's: newest day first, newest first
    /// within a day (requirement 14.9).
    func historyDays(for snapshot: InsightsSnapshot) -> [HistoryDay] {
        snapshot.dayGroups.map { group in
            let id = Self.dayID(group.dayStart, calendar: calendar)
            return HistoryDay(
                id: id, identifier: "history.day.\(id)", title: dayTitle(group.dayStart), rows: group.expenses.map(historyRow))
        }
    }
    func historyRow(_ expense: ExpenseSnapshot) -> HistoryRow {
        let card = expense.cardID.flatMap { cards[$0] }
        let presentation = CapturePresentation(expense: expense, cardName: card?.displayName, formatter: formatter)
        let text = CaptureText(presentation)
        let category = categoryDisplay(for: expense.categoryID)
        let time = timeText(expense.paymentDate)
        return HistoryRow(
            id: expense.id, identifier: "history.row.\(expense.id.uuidString)", presentation: presentation,
            categoryTitle: category.title,
            categorySymbolName: category.symbolName, categoryColorToken: category.colorToken, cardColorToken: card?.colorToken, timeText: time,
            route: Self.route(for: expense),
            accessibilityLabel: Self.spoken([text.amount, text.merchant, category.title, text.card, time])
        )
    }
    /// The category's name and icon, "Uncategorized" with a tray for a payment that is not filed yet. A category
    /// that no longer exists keeps its row, like the breakdown does.
    private func categoryDisplay(for id: UUID?) -> (title: String, symbolName: String, colorToken: String) {
        guard let id else { return (String(localized: "insights.category.uncategorized"), "tray", "gray") }
        let category = categories[id]
        return (
            category?.name ?? String(localized: "insights.category.unknown"),
            category?.symbolName ?? "questionmark", category?.colorToken ?? "gray"
        )
    }
    /// A filed expense opens in the editor; a payment with no category opens its picker.
    static func route(for expense: ExpenseSnapshot) -> AppRoute {
        expense.isPending ? .categoryPicker(expense.id) : .editExpense(expense.id)
    }
    /// "2026-05-04": sorts the way the days do and is the same in every language, for identifiers.
    static func dayID(_ day: Date, calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: day)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
    private func dayTitle(_ day: Date) -> String {
        let style = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
        return day.formatted(style.weekday(.wide).day().month(.wide))
    }
    private func timeText(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(date: .omitted, time: .shortened, locale: locale, calendar: calendar, timeZone: calendar.timeZone))
    }
}
