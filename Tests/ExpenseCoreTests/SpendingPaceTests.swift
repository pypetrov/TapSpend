import Foundation
import Testing
@testable import ExpenseCore

/// Requirements 32.3, 32.5, 32.7, 32.8, 32.10 and 32.12 by example: the projection, the daily allowance, local-day
/// counting across a clock change, and the running totals against a shorter preceding month.
@Suite("Spending pace")
struct SpendingPaceTests {
    private let sofia = CalendarFixtures.calendar("Europe/Sofia")
    private let calculator = SpendingPaceCalculator()

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12) -> Date {
        sofia.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }
    private func interval(_ period: ExpensePeriod, at now: Date) throws -> DateInterval {
        try PeriodResolver().interval(for: period, now: now, calendar: sofia)
    }
    private func expense(_ amount: Decimal, _ currency: CurrencyCode = .eur, on date: Date) -> ExpenseSnapshot {
        ExpenseSnapshot(money: Money(amount: amount, currency: currency), paymentDate: date)
    }

    @Test func onlyTodayThisWeekThisMonthAndThisYearAreCurrentPeriods() {
        let current: [ExpensePeriod] = [.today, .thisWeek, .thisMonth, .thisYear]
        let other: [ExpensePeriod] = [.yesterday, .lastWeek, .lastMonth, .custom(start: date(2027, 1, 1), end: date(2027, 12, 31))]
        #expect(current.allSatisfy(\.isCurrent) && !other.contains(where: \.isCurrent))
    }

    @Test func theProjectionIsTheDailyAverageOverTheWholePeriod() throws {
        let now = date(2027, 1, 10)
        let pace = calculator.pace(currency: .eur, spent: 100, previousTotal: 250, interval: try interval(.thisMonth, at: now),
                                   now: now, calendar: sofia, limit: nil)
        #expect(pace.periodDays == 31 && pace.elapsedDays == 10 && pace.remainingDays == 22)
        #expect(pace.projected == 310 && pace.displayedProjection == 310 && pace.projectedDifference == 60)
        #expect(pace.remainingPerDay == nil && pace.displayedRemainingPerDay == nil)
    }

    @Test func shownValuesRoundOnlyAtTheEndHalfUpForTheProjectionAndDownForTheAllowance() throws {
        let now = date(2027, 1, 3)
        let pace = calculator.pace(currency: .eur, spent: 10, previousTotal: 0, interval: try interval(.thisMonth, at: now),
                                   now: now, calendar: sofia, limit: 100)
        // 10 × 31 ÷ 3 = 103.333…; 90 ÷ 29 = 3.1034…
        #expect(pace.displayedProjection == Decimal(string: "103.33"))
        #expect(pace.displayedRemainingPerDay == Decimal(string: "3.10"))
        #expect(pace.displayedRemainingPerDay! * Decimal(pace.remainingDays) <= 90)
        // Half away from zero: 1 × 31 ÷ 2 = 15.5 at no fraction digits.
        let yen = calculator.pace(currency: .jpy, spent: 1, previousTotal: 0, interval: try interval(.thisMonth, at: date(2027, 1, 2)),
                                  now: date(2027, 1, 2), calendar: sofia, limit: nil)
        #expect(yen.displayedProjection == 16)
    }

    @Test func aSpentLimitLeavesNothingPerDay() throws {
        let now = date(2027, 1, 20)
        let pace = calculator.pace(currency: .eur, spent: 120, previousTotal: 0, interval: try interval(.thisMonth, at: now),
                                   now: now, calendar: sofia, limit: 100)
        #expect(pace.remainingPerDay == 0 && pace.displayedRemainingPerDay == 0)
    }

    @Test func aDayAndTheLastDayOfAPeriodProjectExactlyWhatWasSpent() throws {
        let today = calculator.pace(currency: .eur, spent: 42, previousTotal: 0, interval: try interval(.today, at: date(2027, 1, 5)),
                                    now: date(2027, 1, 5), calendar: sofia, limit: nil)
        #expect(today.periodDays == 1 && today.elapsedDays == 1 && today.projected == 42)
        let lastDay = date(2027, 1, 31, 23)
        let month = calculator.pace(currency: .eur, spent: 42, previousTotal: 0, interval: try interval(.thisMonth, at: lastDay),
                                    now: lastDay, calendar: sofia, limit: 50)
        #expect(month.elapsedDays == 31 && month.projected == 42 && month.remainingPerDay == 8)
        let firstDay = date(2027, 1, 1, 0)
        let start = calculator.pace(currency: .eur, spent: 1, previousTotal: 0, interval: try interval(.thisMonth, at: firstDay),
                                    now: firstDay, calendar: sofia, limit: nil)
        #expect(start.elapsedDays == 1 && start.projected == 31)
    }

    @Test func aDaylightSavingDayCountsAsOneDay() throws {
        // Sofia moves its clocks forward on 28 March 2027, so that week has a 23-hour day.
        let now = date(2027, 3, 28, 22)
        let week = try interval(.thisWeek, at: now)
        let pace = calculator.pace(currency: .eur, spent: 70, previousTotal: 0, interval: week, now: now, calendar: sofia, limit: nil)
        #expect(pace.periodDays == 7 && pace.elapsedDays == 7 && pace.projected == 70)
        #expect(week.duration == 7 * 86_400 - 3_600)
        let year = calculator.pace(currency: .eur, spent: 0, previousTotal: 0, interval: try interval(.thisYear, at: now),
                                   now: now, calendar: sofia, limit: nil)
        #expect(year.periodDays == 365 && year.elapsedDays == 87)
    }

    @Test func runningTotalsCompareTheSameDayAndAShorterPrecedingMonthStopsAtItsLastDay() throws {
        let now = date(2027, 3, 31, 20)
        let march = try interval(.thisMonth, at: now)
        let february = try interval(.lastMonth, at: now)
        let expenses = [
            expense(10, on: date(2027, 3, 1)), expense(5, on: date(2027, 3, 31, 8)), expense(99, .usd, on: date(2027, 3, 2)),
            expense(4, on: date(2027, 2, 1)), expense(6, on: date(2027, 2, 28)),
            expense(1000, on: date(2027, 1, 31)),
        ]
        let series = calculator.cumulative(expenses: expenses, currency: .eur, interval: march, preceding: february, now: now, calendar: sofia)
        #expect(series.current.count == 31 && series.previous.count == 28)
        #expect(series.current.first == CumulativePoint(dayIndex: 1, runningTotal: 10))
        #expect(series.current.last == CumulativePoint(dayIndex: 31, runningTotal: 15))
        #expect(series.previous.last?.runningTotal == 10)
        // Day 31 of March against February's last day, the 28th.
        #expect(series.samePointDifference == 5)
        // Earlier in the month the series stops at today and compares the same day.
        let tenth = date(2027, 3, 10)
        let early = calculator.cumulative(expenses: expenses, currency: .eur, interval: march, preceding: february, now: tenth, calendar: sofia)
        #expect(early.current.count == 10 && early.current.last?.runningTotal == 10 && early.samePointDifference == 6)
    }
}
