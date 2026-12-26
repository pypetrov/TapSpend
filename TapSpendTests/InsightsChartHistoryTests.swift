import ExpenseCore
import Foundation
import Testing
@testable import TapSpend
/// Requirements 14.8 to 14.10 and 14.12: how the snapshot's chart buckets and day groups become the
/// chart, the grouped history rows and their routes, and when the empty state shows. The aggregator's
/// own bucketing and ordering are covered by its property tests; these check what the presenter makes of them.
@Suite("Insights chart and history")
struct InsightsChartHistoryTests {
    private static let locale = Locale(identifier: "en_US")
    /// 2027-01-15 08:00 UTC.
    private static let day = Date(timeIntervalSince1970: 1_800_000_000)
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()
    /// 1 to 31 January 2027, the longest period that still gets daily buckets.
    private static let january = DateInterval(
        start: Date(timeIntervalSince1970: 1_798_761_600), end: Date(timeIntervalSince1970: 1_801_440_000))
    private static let groceries = CategorySnapshot(
        id: UUID(), builtInKey: "groceries", name: "Groceries", symbolName: "cart", colorToken: "green")
    private static let revolut = CardSnapshot(id: UUID(), walletName: "Chart test Revolut", colorToken: "purple")
    private let presenter = InsightsPresenter(
        locale: InsightsChartHistoryTests.locale, calendar: InsightsChartHistoryTests.calendar,
        categories: [InsightsChartHistoryTests.groceries.id: InsightsChartHistoryTests.groceries],
        cards: [InsightsChartHistoryTests.revolut.id: InsightsChartHistoryTests.revolut])
    private func decimal(_ text: String) -> Decimal { Decimal(string: text, locale: Locale(identifier: "en_US_POSIX"))! }
    private func expense(
        _ amount: String?, _ currency: CurrencyCode = .eur, at date: Date = InsightsChartHistoryTests.day, merchant: String? = nil,
        category: UUID? = InsightsChartHistoryTests.groceries.id, card: UUID? = nil, id: UUID = UUID()
    ) -> ExpenseSnapshot {
        ExpenseSnapshot(
            id: id, money: amount.map { Money(amount: decimal($0), currency: currency) }, merchant: merchant,
            paymentDate: date, cardID: card, categoryID: category)
    }
    private func snapshot(
        _ expenses: [ExpenseSnapshot], interval: DateInterval = InsightsChartHistoryTests.january, card: UUID? = nil, category: UUID? = nil
    ) -> InsightsSnapshot {
        InsightsAggregator().aggregate(
            expenses: expenses, query: InsightsQuery(interval: interval, cardID: card, categoryID: category), calendar: Self.calendar)
    }
    // MARK: - Chart
    @Test func aPeriodOf31DaysGetsOneDailyBarPerDayWithExactTotalsAndEmptyDays() throws {
        let result = snapshot([
            expense("10.05"), expense("20.05"), expense("0.20", at: Self.day.addingTimeInterval(-86_400)),
        ])
        let chart = try #require(presenter.sections(for: result).first).chart
        #expect(chart.granularity == .day && chart.unit == .day && chart.titleText == "Daily spending")
        #expect(chart.points.count == 31)
        #expect(chart.points.filter { $0.plotValue == 0 }.count == 29)
        let busy = try #require(chart.points.first { $0.label == "January 15" })
        #expect(busy.amountText == "€30.10" && busy.plotValue == 30.1)
        #expect(chart.points.first { $0.label == "January 14" }?.amountText == "€0.20")
        #expect(chart.points.first?.label == "January 1" && chart.points.first?.amountText == "€0.00")
        #expect(chart.peakText == "Highest €30.10, January 15")
        #expect(chart.accessibilityLabel == "Daily spending, EUR, Highest €30.10, January 15")
    }
    @Test func aScrollingChartStartsAtTheBarHoldingNowOrTheLastBarOfAnotherPeriod() throws {
        let chart = try #require(presenter.sections(for: snapshot([expense("1.00")])).first).chart
        let first = try #require(chart.points.first).start
        #expect(chart.focusIndex(now: Self.day) == 14)
        #expect(chart.focusIndex(now: first) == 0)
        // After the period (a past period) and before it (one that has not started): the last bar.
        #expect(chart.focusIndex(now: first.addingTimeInterval(40 * 86_400)) == 30)
        #expect(chart.focusIndex(now: first.addingTimeInterval(-86_400)) == 30)
        let empty = InsightsChart(currency: .eur, granularity: .day, titleText: "", points: [], peakText: nil, accessibilityLabel: "")
        #expect(empty.focusIndex(now: Self.day) == nil)
    }
    @Test func aLongerPeriodGetsOneMonthlyBarPerMonth() throws {
        let threeMonths = DateInterval(start: Self.january.start, end: Self.january.start.addingTimeInterval(90 * 86_400))
        let february = Self.day.addingTimeInterval(31 * 86_400)
        let result = snapshot([expense("10.00"), expense("5.00", at: february)], interval: threeMonths)
        let chart = try #require(presenter.sections(for: result).first).chart
        #expect(chart.granularity == .month && chart.unit == .month && chart.titleText == "Monthly spending")
        #expect(chart.points.map(\.label) == ["January 2027", "February 2027", "March 2027"])
        #expect(chart.points.map(\.amountText) == ["€10.00", "€5.00", "€0.00"])
    }
    @Test func thirtyTwoDaysSwitchToMonthlyBars() throws {
        let interval = DateInterval(start: Self.january.start, end: Self.january.start.addingTimeInterval(32 * 86_400))
        let chart = try #require(presenter.sections(for: snapshot([expense("1.00")], interval: interval)).first).chart
        #expect(chart.granularity == .month)
        #expect(chart.points.count == 2)
    }
    @Test func eachCurrencyHasItsOwnChartWithoutConversion() {
        let sections = presenter.sections(for: snapshot([expense("10.00", .eur), expense("5.00", .usd)]))
        #expect(sections.map(\.chart.currency.rawValue) == ["EUR", "USD"])
        #expect(sections.map { $0.chart.points.map(\.plotValue).reduce(0, +) } == [10, 5])
        #expect(sections.map { $0.chart.points.first { $0.plotValue > 0 }?.amountText } == ["€10.00", "$5.00"])
    }
    @Test func theHighestBarIsTheEarliestOnATieAndZeroSpendingHasNoPeak() throws {
        let day = 86_400.0
        let tied = snapshot([
            expense("4.00", at: Self.day.addingTimeInterval(day)), expense("4.00", at: Self.day), expense("2.00", at: Self.day.addingTimeInterval(2 * day)),
        ])
        #expect(try #require(presenter.sections(for: tied).first).chart.peakText == "Highest €4.00, January 15")
        let zero = try #require(presenter.sections(for: snapshot([expense("0.00")])).first).chart
        #expect(zero.peakText == nil && zero.accessibilityLabel == "Daily spending, EUR")
    }
    @Test func plottingConvertsToDoubleOnlyForThePosition() {
        #expect(InsightsPresenter.plotValue(decimal("1234.56")) == 1234.56)
        let text = presenter.formatter.string(for: Money(amount: decimal("1234.56"), currency: .eur))
        #expect(text == "€1,234.56")
    }
    // MARK: - History order
    @Test func daysAreNewestFirstAndRowsAreNewestFirstWithinADay() {
        let early = Self.day
        let late = Self.day.addingTimeInterval(9 * 3600)
        let older = Self.day.addingTimeInterval(-86_400)
        let result = snapshot([
            expense("1.00", at: older, merchant: "older"), expense("2.00", at: early, merchant: "early"),
            expense("3.00", at: late, merchant: "late"),
        ])
        let days = presenter.historyDays(for: result)
        #expect(days.map(\.id) == ["2027-01-15", "2027-01-14"])
        #expect(days.map(\.identifier) == ["history.day.2027-01-15", "history.day.2027-01-14"])
        #expect(days.map { $0.rows.map { $0.text.merchant } } == [["late", "early"], ["older"]])
    }
    @Test func equalTimesKeepTheSameOrderWhateverTheInputOrder() {
        let ids = (0..<4).map { _ in UUID() }
        let expenses = ids.map { expense("1.00", id: $0) }
        let forward = presenter.historyDays(for: snapshot(expenses)).flatMap { $0.rows.map(\.id) }
        let backward = presenter.historyDays(for: snapshot(expenses.reversed())).flatMap { $0.rows.map(\.id) }
        #expect(forward == backward)
        #expect(Set(forward) == Set(ids))
    }
    // MARK: - Rows and routes
    @Test func aFiledRowShowsAmountMerchantCategoryCardAndTimeAndOpensTheEditor() {
        let filed = expense("12.50", merchant: "Chart test cafe", card: Self.revolut.id)
        let row = presenter.historyRow(filed)
        #expect(row.id == filed.id && row.identifier == "history.row.\(filed.id.uuidString)")
        #expect(row.presentation.amount == .formatted("€12.50"))
        #expect(row.text.merchant == "Chart test cafe" && row.text.card == "Chart test Revolut")
        #expect(row.categoryTitle == "Groceries" && row.categorySymbolName == "cart" && row.categoryColorToken == "green")
        #expect(row.cardColorToken == "purple")
        #expect(row.timeText.contains("8:00"))
        #expect(row.route == .editExpense(filed.id))
        #expect(row.accessibilityLabel.hasPrefix("€12.50, Chart test cafe, Groceries, Chart test Revolut, "))
    }
    @Test func aPendingRowNamesWhatIsMissingAndOpensThePicker() {
        let pending = expense(nil, category: nil)
        let row = presenter.historyRow(pending)
        #expect(row.presentation.amount == .needsReview && row.text.amount == "Amount needs review")
        #expect(row.text.merchant == "Unknown merchant" && row.text.card == "No card")
        #expect(row.categoryTitle == "Uncategorized" && row.categorySymbolName == "tray")
        #expect(row.cardColorToken == nil)
        #expect(row.route == .categoryPicker(pending.id))
    }
    @Test func aPendingPaymentWithAnAmountAlsoOpensThePickerAndAFiledOneTheEditor() {
        let pending = expense("7.50", category: nil)
        let filed = expense("7.50")
        #expect(InsightsPresenter.route(for: pending) == .categoryPicker(pending.id))
        #expect(InsightsPresenter.route(for: filed) == .editExpense(filed.id))
    }
    // MARK: - Empty state
    @Test func nothingMatchingTheFiltersIsEmptyWithNoDaysOrSections() {
        let stored = [expense("10.00", card: Self.revolut.id)]
        #expect(!snapshot(stored).isEmpty)
        let nextDay = DateInterval(start: Self.january.end, end: Self.january.end.addingTimeInterval(86_400))
        for result in [snapshot(stored, card: UUID()), snapshot(stored, category: UUID()), snapshot(stored, interval: nextDay), snapshot([])] {
            #expect(result.isEmpty)
            #expect(presenter.historyDays(for: result).isEmpty && presenter.sections(for: result).isEmpty)
        }
        #expect(!snapshot(stored, card: Self.revolut.id, category: Self.groceries.id).isEmpty)
    }
    @Test func aPaymentWithoutAnAmountIsNotAnEmptyState() {
        let result = snapshot([expense(nil, category: nil)])
        #expect(!result.isEmpty && presenter.sections(for: result).isEmpty)
        #expect(presenter.historyDays(for: result).flatMap(\.rows).count == 1)
    }
}
