import ExpenseCore
import Foundation

/// The Selection_Chip's words (requirement 33.7): what is selected, how many payments it lists and their totals.
struct SelectionChip: Equatable {
    /// "Mon, Dec 14 · 6 expenses · €42.50 · $9.00", or "Dec 14–20 · …" for a range.
    let text: String
}

extension InsightsPresenter {
    /// `members` are the payments the selection lists, before any merchant search.
    func chip(for selection: ChartSelection, buckets: [ChartBucket], granularity: ChartGranularity,
              members: [ExpenseSnapshot]) -> SelectionChip? {
        guard !buckets.isEmpty else { return nil }
        let last = min(selection.lastBucket, buckets.count - 1)
        let first = min(selection.firstBucket, last)
        let totals = selection.totals(members)
            .sorted { $0.key < $1.key }
            .map { formatter.string(for: Money(amount: $0.value, currency: $0.key)) }
        let parts = [selectionTitle(from: buckets[first].start, to: buckets[last].start, granularity: granularity),
                     Self.countText(members.count)] + totals
        return SelectionChip(text: parts.joined(separator: " · "))
    }

    private func selectionTitle(from first: Date, to last: Date, granularity: ChartGranularity) -> String {
        let style = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
        guard first < last else {
            switch granularity {
            case .day: return first.formatted(style.weekday(.abbreviated).day().month(.abbreviated))
            case .month: return first.formatted(style.month(.wide).year())
            }
        }
        let interval = Date.IntervalFormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
        switch granularity {
        case .day: return (first..<last).formatted(interval.day().month(.abbreviated))
        case .month: return (first..<last).formatted(interval.month(.abbreviated).year())
        }
    }
}
