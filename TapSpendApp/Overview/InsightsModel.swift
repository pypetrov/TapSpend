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
    @ObservationIgnored private let now: () -> Date

    init(store: any InsightsStoring, calendar: Calendar, locale: Locale = .current, now: @escaping () -> Date = { Date() }) {
        self.store = store
        self.calendar = calendar
        self.locale = locale
        self.now = now
    }

    /// Loads the result for `query`, then recomputes it on every store change until the calling task is
    /// cancelled. A view that shows a different query cancels this and starts it again with the new one.
    /// With `preceding`, each section also gets the Insights tab's extra lines: the average per day, the change
    /// from that period and the top merchants. With `isCurrentPeriod` as well, it gets the Spending_Pace_Section,
    /// which takes the place of the change line (requirements 27.16 and 32.13).
    func observe(query: InsightsQuery, preceding: DateInterval? = nil, isCurrentPeriod: Bool = false) async {
        await observeStoreChanges(subscribe: { store.changes() }, reload: {
            await reload(query: query, preceding: preceding, isCurrentPeriod: isCurrentPeriod)
        })
    }

    /// Loads and computes once. A failed read keeps what is already shown; a read for a query that was
    /// replaced in the meantime is dropped, so an older period never overwrites a newer one.
    func reload(query: InsightsQuery, preceding: DateInterval? = nil, isCurrentPeriod: Bool = false) async {
        let stored = ExpenseQuery(interval: query.interval, cardID: query.cardID, categoryID: query.categoryID)
        guard let expenses = try? await store.query(stored) else { return }
        let categories = (try? await store.categories()) ?? []
        let cards = (try? await store.cards()) ?? []
        var previousExpenses: [ExpenseSnapshot]?
        if let preceding {
            let before = ExpenseQuery(interval: preceding, cardID: query.cardID, categoryID: query.categoryID)
            // The change needs both periods; without the older one the lines are left out rather than wrong.
            previousExpenses = try? await store.query(before)
        }
        guard !Task.isCancelled else { return }
        let result = aggregator.aggregate(expenses: expenses, query: query, calendar: calendar)
        let presenter = InsightsPresenter(
            locale: locale, calendar: calendar,
            categories: Dictionary(categories.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first }),
            cards: Dictionary(cards.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        )
        snapshot = result
        var built = presenter.sections(for: result)
        if let previousExpenses, let preceding {
            let extras = InsightsExtras()
            let pacer = SpendingPaceCalculator()
            let dayStarts = SpendingPaceCalculator.dayStarts(of: query.interval, calendar: calendar)
            let comparisons = extras.comparisons(current: expenses, previous: previousExpenses)
            let merchants = extras.topMerchants(expenses, query: query, limit: 5)
            let today = now()
            for index in built.indices {
                let currency = built[index].currency
                guard let insights = result.currencies.first(where: { $0.currency == currency }),
                      let comparison = comparisons.first(where: { $0.currency == currency }) else { continue }
                built[index].extras = presenter.extras(
                    currency: currency, comparison: comparison,
                    average: extras.averagePerDay(total: insights.total, interval: query.interval, now: today, calendar: calendar),
                    merchants: merchants[currency] ?? [])
                guard isCurrentPeriod else { continue }
                // The budget remaining per day joins in task 17.7, so no limit yet.
                let pace = pacer.pace(
                    currency: currency, spent: insights.total, previousTotal: comparison.previous, interval: query.interval,
                    now: today, calendar: calendar, limit: nil)
                let series = pacer.cumulative(
                    expenses: expenses + previousExpenses, currency: currency, interval: query.interval, preceding: preceding,
                    now: today, calendar: calendar)
                built[index].pace = presenter.pace(pace, series: series, dayStarts: dayStarts)
            }
        }
        sections = built
        days = presenter.historyDays(for: result)
    }
}
