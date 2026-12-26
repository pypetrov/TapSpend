import ExpenseCore
import Foundation
import Observation

/// The Activity tab's list: the expenses matching the filters, grouped by day, newest first, narrowed
/// by the merchant search (requirements 27.8 and 27.9). Rows are identified by the expense id, so a
/// capture or edit changes only the rows it touches. The model loads the period once per store change
/// and applies the search to what is loaded, so typing never reads the store.
@MainActor
@Observable
final class ActivityModel {
    /// The grouped rows for the current filters and search.
    private(set) var days: [HistoryDay] = []
    /// Categories a payment can be filed under, by name.
    private(set) var activeCategories: [CategorySnapshot] = []
    private(set) var hasLoaded = false
    /// How many expenses the period has before the search, to tell an empty period from an empty search.
    private(set) var periodCount = 0
    private(set) var searchText = ""
    /// True after a swipe action could not be saved; the screen says so and nothing changed.
    private(set) var actionFailed = false

    /// The Activity chart of the plotted currency, or nil while nothing with an amount matches the filters.
    private(set) var chart: InsightsChart?
    /// The currencies the chart can plot, in code order. The menu is offered when there are several.
    private(set) var chartCurrencies: [CurrencyCode] = []
    /// The bars the user selected; the list narrows to their payments (requirements 33.5 and 33.6).
    private(set) var chartSelection: ChartSelection?
    /// What the selection stands for, in words.
    private(set) var selectionChip: SelectionChip?
    var isSearching: Bool { !TextNormalizer.walletOrMerchant(searchText).isEmpty }
    var matchingCount: Int { days.reduce(0) { $0 + $1.rows.count } }

    @ObservationIgnored private let store: any ActivityStoring
    @ObservationIgnored private let calendar: Calendar
    @ObservationIgnored private let locale: Locale
    @ObservationIgnored private let defaultCurrency: CurrencyCode
    /// The currency the user picked from the chart's menu, until the filters change.
    @ObservationIgnored private var chosenCurrency: CurrencyCode?
    @ObservationIgnored private var chartSnapshot: InsightsSnapshot?
    /// A drill-down's selection, waiting for the load of the query it was made for.
    @ObservationIgnored private var pendingFocus: (query: InsightsQuery, selection: ChartSelection?)?
    @ObservationIgnored private let aggregator = InsightsAggregator()
    @ObservationIgnored private var loaded: [ExpenseSnapshot] = []
    @ObservationIgnored private var query: InsightsQuery?
    @ObservationIgnored private var presenter: InsightsPresenter?

    init(store: any ActivityStoring, calendar: Calendar, locale: Locale = .current, defaultCurrency: CurrencyCode = .eur) {
        self.store = store
        self.calendar = calendar
        self.locale = locale
        self.defaultCurrency = defaultCurrency
    }

    /// Loads the result for `query`, then reloads on every store change until the calling task is cancelled.
    func observe(query: InsightsQuery) async {
        await observeStoreChanges(subscribe: { store.changes() }, reload: { await reload(query: query) })
    }

    /// Loads once. A failed read keeps what is shown; a read that was replaced in the meantime is dropped.
    func reload(query: InsightsQuery) async {
        let stored = ExpenseQuery(interval: query.interval, cardID: query.cardID, categoryID: query.categoryID)
        guard let expenses = try? await store.query(stored) else { return }
        let categories = (try? await store.categories()) ?? []
        let cards = (try? await store.cards()) ?? []
        guard !Task.isCancelled else { return }
        // A new Filter_State ends the selection and the chosen currency (requirement 33.8).
        if let previous = self.query, previous != query {
            chartSelection = nil
            chosenCurrency = nil
        }
        if let pending = pendingFocus, pending.query == query {
            chartSelection = pending.selection
            pendingFocus = nil
        }
        loaded = expenses
        self.query = query
        presenter = InsightsPresenter(
            locale: locale, calendar: calendar,
            categories: Dictionary(categories.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first }),
            cards: Dictionary(cards.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first }))
        activeCategories = categories.filter(\.isActive).sorted {
            $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
        hasLoaded = true
        chartSnapshot = aggregator.aggregate(expenses: expenses, query: query, calendar: calendar)
        rebuildChart()
        rebuild()
    }

    /// Applies a drill-down's search and Chart_Selection, clearing what it does not set (requirement 34.8). `query`
    /// is the Filter_State after the drill-down: when it differs from what is loaded, the selection waits for its load,
    /// which would otherwise clear it as a filter change.
    func focus(_ focus: ActivityFocus, query: InsightsQuery) {
        searchText = focus.search ?? ""
        if query == self.query {
            pendingFocus = nil
            chartSelection = focus.selection
            rebuild()
        } else {
            pendingFocus = (query, focus.selection)
            chartSelection = nil
            rebuild()
        }
    }

    /// Selects bars, or clears the selection with nil (requirements 33.5, 33.6 and 33.8).
    func select(_ selection: ChartSelection?) {
        guard selection != chartSelection else { return }
        chartSelection = selection
        rebuild()
    }

    /// Plots another of the matching currencies. The selection stays: it is by date, across currencies.
    func plot(_ currency: CurrencyCode) {
        guard chartCurrencies.contains(currency), currency != chart?.currency else { return }
        chosenCurrency = currency
        rebuildChart()
    }

    /// The chart of the plotted currency (requirement 33.4), from the whole result of the filters, not the search.
    private func rebuildChart() {
        guard let snapshot = chartSnapshot, let presenter else { return }
        chartCurrencies = snapshot.currencies.map(\.currency)
        let plotted = chosenCurrency.flatMap { chartCurrencies.contains($0) ? $0 : nil }
            ?? PlottedCurrency.choose(from: loaded, defaultCurrency: defaultCurrency)
        chart = snapshot.currencies.first { $0.currency == plotted }
            .map { presenter.chart(for: $0, granularity: snapshot.granularity) }
    }

    /// Narrows the list to the merchants matching `text` (requirement 27.9). Empty text shows everything.
    func updateSearch(_ text: String) {
        guard text != searchText else { return }
        searchText = text
        rebuild()
    }

    private func rebuild() {
        guard let query, let presenter else { return }
        var members = loaded
        selectionChip = nil
        // A selection that no longer fits the bars (the period changed under it) is dropped.
        if let selection = chartSelection, let snapshot = chartSnapshot, let buckets = snapshot.currencies.first?.chart,
           selection.firstBucket < buckets.count {
            members = selection.members(loaded, buckets: buckets, period: query.interval,
                                        granularity: snapshot.granularity, calendar: calendar)
            selectionChip = presenter.chip(for: selection, buckets: buckets, granularity: snapshot.granularity, members: members)
        } else if chartSelection != nil {
            chartSelection = nil
        }
        // The search applies within the selection (requirement 33.9).
        let matching = MerchantSearch().filter(members, text: searchText)
        periodCount = loaded.count
        days = presenter.historyDays(for: aggregator.aggregate(expenses: matching, query: query, calendar: calendar))
    }

    /// Files the payment under the category (requirement 27.11). Returns true when it is stored.
    func changeCategory(of expenseID: UUID, to categoryID: UUID) async -> Bool {
        await perform { try await store.assign(categoryID: categoryID, to: expenseID, at: Date()) }
    }

    /// Deletes the payment (requirement 25.2). Returns true when it is gone.
    func delete(_ expenseID: UUID) async -> Bool {
        await perform { try await store.deleteExpense(id: expenseID) }
    }

    func dismissFailure() { actionFailed = false }

    private func perform(_ action: () async throws -> Void) async -> Bool {
        actionFailed = false
        do {
            try await action()
            return true
        } catch {
            actionFailed = true
            return false
        }
    }
}
