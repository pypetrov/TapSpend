import Foundation
import Testing
@testable import ExpenseCore

private let calendar = CalendarFixtures.calendar("Europe/Sofia")
private let groceries = UUID(), food = UUID(), drinks = UUID()
private let ubb = UUID(), revolut = UUID()

private func day(_ d: Int, _ hour: Int = 12, month: Int = 3) -> Date {
    CalendarFixtures.date(2027, month, d, hour, 0, in: calendar)
}
private func money(_ text: String, _ currency: CurrencyCode = .eur) -> Money {
    Money(amount: Decimal(string: text, locale: Locale(identifier: "en_US_POSIX"))!, currency: currency)
}
private func expense(_ amount: String?, _ currency: CurrencyCode = .eur, on date: Date,
                     card: UUID? = nil, category: UUID? = nil) -> ExpenseSnapshot {
    ExpenseSnapshot(money: amount.map { money($0, currency) }, paymentDate: date, cardID: card, categoryID: category)
}
private func march(card: UUID? = nil, category: UUID? = nil) -> InsightsQuery {
    InsightsQuery(interval: DateInterval(start: day(1, 0), end: day(1, 0, month: 4)), cardID: card, categoryID: category)
}
private func aggregate(_ expenses: [ExpenseSnapshot], _ query: InsightsQuery) -> InsightsSnapshot {
    InsightsAggregator().aggregate(expenses: expenses, query: query, calendar: calendar)
}

@Suite("Insights aggregation")
struct InsightsAggregatorTests {
    private var sample: [ExpenseSnapshot] {
        [
            expense("10.00", on: day(2), card: ubb, category: groceries),
            expense("5.50", on: day(2, 18), card: ubb, category: food),
            expense("20.00", on: day(9), card: revolut, category: groceries),
            expense("3.00", on: day(9, 20), card: nil, category: nil),          // pending, no card
        ]
    }

    @Test func totalsAndBreakdownsAreExact() throws {
        let snapshot = aggregate(sample, march())
        let eurInsights = try #require(snapshot.currencies.first)
        #expect(snapshot.currencies.count == 1)
        #expect(eurInsights.currency == .eur)
        #expect(eurInsights.total == money("38.50").amount)
        #expect(eurInsights.count == 4)

        #expect(eurInsights.categoryRows.map(\.key) == [.category(groceries), .category(food), .uncategorized])
        #expect(eurInsights.categoryRows.map(\.total) == [money("30").amount, money("5.5").amount, money("3").amount])
        #expect(eurInsights.categoryRows.map(\.count) == [2, 1, 1])
        #expect(eurInsights.categoryRows[0].share == money("30").amount / money("38.5").amount)
    }

    @Test func cardsAreOrderedByTotalWithAnUnknownBucket() throws {
        let eurInsights = try #require(aggregate(sample, march()).currencies.first)
        #expect(eurInsights.cardRows.map(\.key) == [.card(revolut), .card(ubb), .unknown])
        #expect(eurInsights.cardRows.map(\.total) == [money("20").amount, money("15.5").amount, money("3").amount])
    }

    @Test func expensesWithoutAnAmountAreExcludedFromTotalsButListed() throws {
        let withUnknown = sample + [expense(nil, on: day(10))]
        let snapshot = aggregate(withUnknown, march())
        #expect(try #require(snapshot.currencies.first).total == money("38.50").amount)
        #expect(try #require(snapshot.currencies.first).count == 4)
        #expect(snapshot.matchingExpenseCount == 5)
    }

    @Test func currenciesAreNeverMixedOrConverted() throws {
        let mixed = sample + [expense("100", .usd, on: day(3), card: ubb, category: food)]
        let snapshot = aggregate(mixed, march())
        #expect(snapshot.currencies.map(\.currency) == [.eur, .usd])
        #expect(snapshot.currencies[0].total == money("38.5").amount)
        #expect(snapshot.currencies[1].total == money("100").amount)
        #expect(snapshot.currencies[1].categoryRows.map(\.key) == [.category(food)])
    }

    @Test func cardAndCategoryFiltersApply() throws {
        let byCard = aggregate(sample, march(card: ubb))
        #expect(try #require(byCard.currencies.first).total == money("15.5").amount)
        #expect(byCard.matchingExpenseCount == 2)

        // Choosing a category excludes pending payments (they have no category).
        let byCategory = aggregate(sample, march(category: groceries))
        #expect(try #require(byCategory.currencies.first).total == money("30").amount)
        #expect(byCategory.matchingExpenseCount == 2)

        let both = aggregate(sample, march(card: ubb, category: groceries))
        #expect(try #require(both.currencies.first).total == money("10").amount)
    }

    @Test func thePeriodIsHalfOpen() {
        let query = InsightsQuery(interval: DateInterval(start: day(2, 0), end: day(9, 0)))
        let edge = [expense("1", on: day(2, 0)), expense("2", on: day(9, 0)), expense("4", on: day(8, 23))]
        let snapshot = aggregate(edge, query)
        #expect(snapshot.currencies.first?.total == money("5").amount)   // includes the start, excludes the end
    }

    @Test func dayGroupsAreNewestFirstWithNewestPaymentsFirstWithinADay() {
        let snapshot = aggregate(sample, march())
        #expect(snapshot.dayGroups.map { CalendarFixtures.text($0.dayStart, in: calendar) } == ["2027-03-09 00:00", "2027-03-02 00:00"])
        #expect(snapshot.dayGroups[0].expenses.map { $0.money?.amount } == [money("3").amount, money("20").amount])
        #expect(snapshot.dayGroups[1].expenses.map { $0.money?.amount } == [money("5.5").amount, money("10").amount])
    }

    @Test func anEmptyResultIsReportedAsEmpty() {
        let snapshot = aggregate([], march())
        #expect(snapshot.isEmpty)
        #expect(snapshot.currencies.isEmpty)
        #expect(aggregate(sample, march(card: UUID())).isEmpty)
    }

    @Test func equalTotalsAreOrderedDeterministically() {
        let a = expense("5", on: day(2), category: groceries), b = expense("5", on: day(3), category: food)
        #expect(aggregate([a, b], march()).currencies.first?.categoryRows.map(\.key)
                == aggregate([b, a], march()).currencies.first?.categoryRows.map(\.key))
    }
}

@Suite("Insights chart")
struct InsightsChartTests {
    @Test func aMonthGetsOneDailyBucketPerDayIncludingEmptyOnes() throws {
        let snapshot = aggregate([expense("10", on: day(2)), expense("5", on: day(2, 20)), expense("7", on: day(31))], march())
        let chart = try #require(snapshot.currencies.first).chart
        #expect(snapshot.granularity == .day)
        #expect(chart.count == 31)
        #expect(chart[1].total == money("15").amount)
        #expect(chart[30].total == money("7").amount)
        #expect(chart[0].total == 0)
        #expect(chart.reduce(Decimal(0)) { $0 + $1.total } == money("22").amount)
    }

    @Test func thirtyOneDaysUseDailyBucketsAndThirtyTwoUseMonthly() throws {
        func custom(days: Int) throws -> InsightsQuery {
            let start = day(1)
            let end = calendar.date(byAdding: .day, value: days - 1, to: start)!
            return InsightsQuery(interval: try PeriodResolver().interval(for: .custom(start: start, end: end), now: start, calendar: calendar))
        }
        #expect(aggregate([], try custom(days: 31)).granularity == .day)
        #expect(aggregate([], try custom(days: 32)).granularity == .month)
        #expect(aggregate([], try custom(days: 1)).granularity == .day)
    }

    @Test func aYearUsesMonthlyBuckets() throws {
        let interval = try PeriodResolver().interval(for: .thisYear, now: day(10), calendar: calendar)
        let snapshot = aggregate([expense("8", on: day(10)), expense("2", on: day(20, month: 7))], InsightsQuery(interval: interval))
        let chart = try #require(snapshot.currencies.first).chart
        #expect(snapshot.granularity == .month)
        #expect(chart.count == 12)
        #expect(chart[2].total == money("8").amount)
        #expect(chart[6].total == money("2").amount)
    }

    @Test func aDaylightSavingMonthStillHasOneBucketPerLocalDay() throws {
        let interval = try PeriodResolver().interval(for: .thisMonth, now: day(10), calendar: calendar)
        let chart = try #require(aggregate([expense("1", on: day(28, 12))], InsightsQuery(interval: interval)).currencies.first).chart
        #expect(chart.count == 31)
        #expect(Set(chart.map(\.start)).count == 31)
    }
}
