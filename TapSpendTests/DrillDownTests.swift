import ExpenseCore
import Foundation
import Testing
@testable import TapSpend

/// Requirement 34 below the screens: the route that opens Activity, how a focus changes the shared filters, the focus
/// each Insights row carries, and how the Activity list takes the search and selection.
@MainActor
@Suite("Drill-down")
struct DrillDownTests {
    private struct NoOptions: FilterOptionsStoring {
        func categories() async throws -> [CategorySnapshot] { [] }
        func cards() async throws -> [CardSnapshot] { [] }
        func changes() -> AsyncStream<Void> { AsyncStream { $0.finish() } }
    }
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()
    private static let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let card = UUID()
    private let category = UUID()

    private func filterModel() -> OverviewFilterModel {
        OverviewFilterModel(store: NoOptions(), calendar: Self.calendar, now: { Self.now })
    }

    // MARK: - Route

    @Test func theRouteSelectsActivityAndHandsOverEachFocusOnce() async {
        let router = AppRouter(expenseExists: { _ in true })
        await router.sceneDidBecomeReady()
        let focus = ActivityFocus(category: .only(category))
        await router.open(.activity(focus))
        #expect(router.selectedTab == .activity && router.presented == nil)
        #expect(router.activityFocus == focus && router.activityFocusCount == 1)
        // The same focus again still counts as a new drill-down.
        await router.open(.activity(focus))
        #expect(router.activityFocusCount == 2)
        #expect(AppRoute.activity(focus).presentation == .root)
    }

    // MARK: - Filter_State

    @Test func aFocusSetsWhatItNamesAndKeepsTheRest() throws {
        let filter = filterModel()
        filter.select(.lastMonth)
        filter.selectCard(card)
        filter.apply(ActivityFocus(category: .only(category)))
        #expect(filter.period == .lastMonth && filter.cardID == card && filter.categoryID == category)
        filter.apply(ActivityFocus(card: .all))
        #expect(filter.period == .lastMonth && filter.cardID == nil && filter.categoryID == category)
        // Home: This month, all cards, and its category or all categories (34.6, 34.7).
        filter.selectCard(card)
        filter.apply(.homeMonth())
        #expect(filter.period == .thisMonth && filter.cardID == nil && filter.categoryID == nil)
        let thisMonth = try PeriodResolver().interval(for: .thisMonth, now: Self.now, calendar: Self.calendar)
        #expect(filter.query.interval == thisMonth)
        filter.apply(.homeMonth(category: .only(category)))
        #expect(filter.categoryID == category)
    }

    @Test func homeKeepsTheCategoryOfAnInsightsRowButUsesItsOwnPeriodAndCards() {
        let row = ActivityFocus(category: .only(category))
        #expect(row.onHome == .homeMonth(category: .only(category)))
        let pending = ActivityFocus(opensPendingInbox: true)
        #expect(pending.onHome == pending)
    }

    // MARK: - Rows

    @Test func eachInsightsRowOpensItsOwnPayments() throws {
        let food = CategorySnapshot(id: category, builtInKey: "food", name: "Food", symbolName: "fork.knife", colorToken: "orange")
        let revolut = CardSnapshot(id: card, walletName: "Revolut Visa", colorToken: "purple")
        let presenter = InsightsPresenter(locale: Locale(identifier: "en_US"), calendar: Self.calendar,
                                          categories: [food.id: food], cards: [revolut.id: revolut])
        func pay(_ category: UUID?, _ card: UUID?) -> ExpenseSnapshot {
            ExpenseSnapshot(money: Money(amount: 5, currency: .eur), merchant: "Lidl", paymentDate: Self.now, cardID: card, categoryID: category)
        }
        let interval = try PeriodResolver().interval(for: .thisMonth, now: Self.now, calendar: Self.calendar)
        let snapshot = InsightsAggregator().aggregate(
            expenses: [pay(category, card), pay(nil, nil)], query: InsightsQuery(interval: interval), calendar: Self.calendar)
        let section = try #require(presenter.sections(for: snapshot).first)
        #expect(section.categoryRows.first { $0.id == "food" }?.focus == ActivityFocus(category: .only(category)))
        #expect(section.categoryRows.first { $0.id == "uncategorized" }?.focus == ActivityFocus(opensPendingInbox: true))
        #expect(section.cardRows.first { $0.id == card.uuidString }?.focus == ActivityFocus(card: .only(card)))
        // The Unknown card cannot be expressed as a filter, so it opens nothing (34.4).
        let unknown = try #require(section.cardRows.first { $0.id == "unknown" })
        #expect(unknown.focus == nil)
        let lidl = try #require(InsightsExtras().topMerchants(
            [pay(category, card)], query: InsightsQuery(interval: interval), limit: 1)[.eur]?.first)
        #expect(presenter.merchantRow(lidl, currency: .eur).focus == ActivityFocus(search: "Lidl"))
    }

    // MARK: - Activity list

    @Test func theListTakesTheFocusSearchAndSelectionAfterTheLoadOfItsQuery() async throws {
        let fixture = try await CategoryFixture.make()
        defer { fixture.destroy() }
        let noon = Date(timeIntervalSince1970: TimeInterval(1_800_000_000 - 1_800_000_000 % 86_400 + 12 * 3_600))
        var ids: [String: UUID] = [:]
        for (merchant, daysAgo) in [("Lidl", 0.0), ("Billa", 1.0)] {
            ids[merchant] = try await fixture.repository.capture(
                CapturedPaymentInput(amount: "5.00", merchant: merchant, cardName: nil),
                at: noon.addingTimeInterval(-daysAgo * 86_400), defaultCurrency: .eur).expense.id
        }
        let wide = InsightsQuery(interval: DateInterval(start: noon.addingTimeInterval(-5 * 86_400), end: noon.addingTimeInterval(5 * 86_400)))
        // One day shorter at the start, so its bucket 4 is today's.
        let narrow = InsightsQuery(interval: DateInterval(start: noon.addingTimeInterval(-4 * 86_400), end: wide.interval.end))
        let model = ActivityModel(store: fixture.repository, calendar: Self.calendar, locale: Locale(identifier: "en_US"))
        await model.reload(query: wide)
        model.updateSearch("billa")
        // Same query: the selection and search apply at once; the old search is replaced.
        model.focus(ActivityFocus(search: "lidl", selection: ChartSelection(bucket: 5)), query: wide)
        #expect(model.searchText == "lidl" && model.chartSelection == ChartSelection(bucket: 5) && model.matchingCount == 1)
        // A focus with no search or selection clears both (34.8).
        model.focus(ActivityFocus(), query: wide)
        #expect(model.searchText.isEmpty && model.chartSelection == nil && model.matchingCount == 2)
        // A new query: the selection waits for its load, which would otherwise clear it as a filter change.
        model.focus(ActivityFocus(selection: ChartSelection(bucket: 4)), query: narrow)
        #expect(model.chartSelection == nil)
        await model.reload(query: narrow)
        let listed = model.days.flatMap(\.rows).map(\.id)
        let lidl = try #require(ids["Lidl"])
        #expect(model.chartSelection == ChartSelection(bucket: 4) && listed == [lidl])
        // A later filter change clears it as usual (33.8).
        await model.reload(query: wide)
        #expect(model.chartSelection == nil)
    }
}
