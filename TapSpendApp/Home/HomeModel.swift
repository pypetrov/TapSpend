import ExpenseCore
import Foundation
import Observation

/// The catalog keys Home builds in code, for the catalog-completeness test. All text lives in
/// `Localizable.xcstrings` (requirement 17.6).
enum HomeText {
    static let catalogKeys = [
        "home.title", "home.thisMonth.title", "home.lastMonth.label", "home.change.up %@", "home.change.down %@",
        "home.change.same", "home.categories.title", "home.recent.title", "home.seeAll", "home.empty.title",
        "home.empty.description",
    ]
}

/// One currency on Home: this month's total, how it differs from last month, and the top categories
/// (requirements 27.3 and 27.5). Already written as text.
struct HomeSummary: Identifiable, Equatable {
    let currency: CurrencyCode
    /// The Hero_Amount.
    let thisMonthText: String
    /// "Last month" and its total, as a Figure_Label and a Key_Figure.
    let lastMonth: FigureText
    /// "€12.00 more than last month", "€5.00 less than last month" or "Same as last month", as a Change_Badge.
    let change: ChangeText
    /// The whole summary for VoiceOver.
    let accessibilityLabel: String
    /// Up to three categories of this month by total.
    let categoryRows: [InsightsRow]
    var id: String { currency.rawValue }
}

/// What Home shows besides the banners: This month against Last month, the top three categories of this
/// month per currency, and the five newest payments (requirements 27.3, 27.5 and 27.6). It always reads the
/// current and previous calendar month and ignores the Activity and Insights filters.
@MainActor
@Observable
final class HomeModel {
    /// How many recent payments Home lists.
    static let recentLimit = 5
    private(set) var summaries: [HomeSummary] = []
    private(set) var recent: [HistoryRow] = []
    private(set) var hasLoaded = false

    @ObservationIgnored private let store: any HomeStoring
    @ObservationIgnored private let calendar: Calendar
    @ObservationIgnored private let locale: Locale
    @ObservationIgnored private let now: () -> Date

    init(store: any HomeStoring, calendar: Calendar = .autoupdatingCurrent, locale: Locale = .current,
         now: @escaping () -> Date = { Date() }) {
        self.store = store
        self.calendar = calendar
        self.locale = locale
        self.now = now
    }

    /// Loads Home's figures, then reloads on every store change until the calling task is cancelled.
    func observe() async {
        await observeStoreChanges(subscribe: { store.changes() }, reload: { await reload() })
    }

    /// Loads once. A failed read keeps what is shown.
    func reload() async {
        let resolver = PeriodResolver()
        let moment = now()
        guard let thisMonth = try? resolver.interval(for: .thisMonth, now: moment, calendar: calendar),
              let lastMonth = try? resolver.interval(for: .lastMonth, now: moment, calendar: calendar),
              let current = try? await store.query(ExpenseQuery(interval: thisMonth)),
              let previous = try? await store.query(ExpenseQuery(interval: lastMonth)),
              let newest = try? await store.recent(limit: Self.recentLimit) else { return }
        let categories = (try? await store.categories()) ?? []
        let cards = (try? await store.cards()) ?? []
        guard !Task.isCancelled else { return }
        let presenter = InsightsPresenter(
            locale: locale, calendar: calendar,
            categories: Dictionary(categories.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first }),
            cards: Dictionary(cards.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first }))
        let extras = InsightsExtras()
        let snapshot = InsightsAggregator().aggregate(
            expenses: current, query: InsightsQuery(interval: thisMonth), calendar: calendar)
        let top = extras.topCategories(snapshot, limit: 3)
        summaries = extras.comparisons(current: current, previous: previous).map { comparison in
            Self.summary(comparison, categories: top[comparison.currency] ?? [], presenter: presenter)
        }
        recent = newest.map(presenter.historyRow)
        hasLoaded = true
    }

    private static func summary(_ comparison: PeriodComparison, categories: [CategoryRow], presenter: InsightsPresenter) -> HomeSummary {
        let currency = comparison.currency
        func money(_ amount: Decimal) -> String { presenter.formatter.string(for: Money(amount: amount, currency: currency)) }
        let change = InsightsPresenter.change(
            comparison.difference, in: currency,
            more: { String(localized: "home.change.up \(money($0))") },
            less: { String(localized: "home.change.down \(money($0))") },
            same: { String(localized: "home.change.same") })
        let thisMonth = money(comparison.current)
        let lastMonth = FigureText(label: String(localized: "home.lastMonth.label"), value: money(comparison.previous))
        return HomeSummary(
            currency: currency, thisMonthText: thisMonth, lastMonth: lastMonth, change: change,
            accessibilityLabel: InsightsPresenter.spoken([
                String(localized: "home.thisMonth.title"), thisMonth, change.text, lastMonth.accessibilityLabel,
            ]),
            categoryRows: categories.map { presenter.categoryRow($0, currency: currency) })
    }
}
