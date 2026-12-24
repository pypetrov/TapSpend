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

    var isSearching: Bool { !TextNormalizer.walletOrMerchant(searchText).isEmpty }
    var matchingCount: Int { days.reduce(0) { $0 + $1.rows.count } }

    @ObservationIgnored private let store: any ActivityStoring
    @ObservationIgnored private let calendar: Calendar
    @ObservationIgnored private let locale: Locale
    @ObservationIgnored private let aggregator = InsightsAggregator()
    @ObservationIgnored private var loaded: [ExpenseSnapshot] = []
    @ObservationIgnored private var query: InsightsQuery?
    @ObservationIgnored private var presenter: InsightsPresenter?

    init(store: any ActivityStoring, calendar: Calendar, locale: Locale = .current) {
        self.store = store
        self.calendar = calendar
        self.locale = locale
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
        rebuild()
    }

    /// Narrows the list to the merchants matching `text` (requirement 27.9). Empty text shows everything.
    func updateSearch(_ text: String) {
        guard text != searchText else { return }
        searchText = text
        rebuild()
    }

    private func rebuild() {
        guard let query, let presenter else { return }
        let matching = MerchantSearch().filter(loaded, text: searchText)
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
