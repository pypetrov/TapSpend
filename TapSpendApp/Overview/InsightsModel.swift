import ExpenseCore
import Foundation
import Observation

/// The Overview's per-currency totals and category and card breakdowns (requirements 14.3 to 14.7 and 14.11).
///
/// It loads the expenses of the query's period, lets the pure `InsightsAggregator` do the sums, and
/// keeps the result current while `observe(query:)` runs. The snapshot is kept whole so the charts and
/// the grouped history (task 9.3) read the same result as the breakdowns. The calendar is the filter's
/// own, so the model buckets days and months the way the filters resolved the period.
@MainActor
@Observable
final class InsightsModel {
    /// The last result, or nil until the first load finishes.
    private(set) var snapshot: InsightsSnapshot?
    /// One section per currency, ordered by currency code. Never summed across currencies.
    private(set) var sections: [InsightsSection] = []
    /// The matching expenses grouped by day, newest day first (requirement 14.9).
    private(set) var days: [HistoryDay] = []

    var hasLoaded: Bool { snapshot != nil }
    /// True when nothing matches the filters (requirement 14.12). False before the first load.
    var isEmpty: Bool { snapshot?.isEmpty ?? false }

    @ObservationIgnored private let store: any InsightsStoring
    @ObservationIgnored private let calendar: Calendar
    @ObservationIgnored private let locale: Locale
    @ObservationIgnored private let aggregator = InsightsAggregator()

    init(store: any InsightsStoring, calendar: Calendar, locale: Locale = .current) {
        self.store = store
        self.calendar = calendar
        self.locale = locale
    }

    /// Loads the result for `query`, then recomputes it on every store change until the calling task is
    /// cancelled. A view that shows a different query cancels this and starts it again with the new one.
    func observe(query: InsightsQuery) async {
        await observeStoreChanges(subscribe: { store.changes() }, reload: { await reload(query: query) })
    }

    /// Loads and computes once. A failed read keeps what is already shown; a read for a query that was
    /// replaced in the meantime is dropped, so an older period never overwrites a newer one.
    func reload(query: InsightsQuery) async {
        let stored = ExpenseQuery(interval: query.interval, cardID: query.cardID, categoryID: query.categoryID)
        guard let expenses = try? await store.query(stored) else { return }
        let categories = (try? await store.categories()) ?? []
        let cards = (try? await store.cards()) ?? []
        guard !Task.isCancelled else { return }
        let result = aggregator.aggregate(expenses: expenses, query: query, calendar: calendar)
        let presenter = InsightsPresenter(
            locale: locale, calendar: calendar,
            categories: Dictionary(categories.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first }),
            cards: Dictionary(cards.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        )
        snapshot = result
        sections = presenter.sections(for: result)
        days = presenter.historyDays(for: result)
    }
}
