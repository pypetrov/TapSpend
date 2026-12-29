import Foundation
import PropertyBased
import Testing
@testable import ExpenseCore

/// Feature: apple-pay-expense-tracker, Property 28: Home and Insights projections.
/// Validates: Requirements 27.3, 27.5, 27.14, 27.15, 27.16, 32.4.
@Suite("Property 28: Home and Insights projections")
struct ProjectionsPropertyTests {
    private static let merchants: [String?] = [
        nil, "Lidl", "LIDL ", "lídl", "Billa", "Shell", "shell  ", "Кауфланд", "Shop 1", "Shop 2", "Shop 3", "Shop 4", "Shop 5",
    ]

    /// An insights-style expense with a merchant from a small pool, so groups form.
    private static let expense = zip(InsightsGen.expense, Gen.int(in: 0...(merchants.count - 1))).map { expense, index in
        var copy = expense
        copy.merchant = merchants[index]
        copy.normalizedMerchant = merchants[index].map(TextNormalizer.walletOrMerchant)
        return copy
    }

    /// The same, with amounts from three values, so merchants often tie and the tie-break matters.
    private static let tiedExpense = zip(expense, Gen.int(in: 1...3)).map { expense, step in
        var copy = expense
        if let money = copy.money { copy.money = Money(amount: Decimal(step * 10), currency: money.currency) }
        return copy
    }

    private static func total(_ expenses: [ExpenseSnapshot], _ currency: CurrencyCode) -> Decimal {
        expenses.reduce(Decimal(0)) { $0 + ($1.money?.currency == currency ? $1.money!.amount : 0) }
    }

    // MARK: Comparisons (27.3, 27.16)

    @Test func comparisonsAreThePerCurrencyTotalsOfBothPeriods() async {
        await propertyCheck(count: 500, input: Self.expense.array(of: 0...25), Self.expense.array(of: 0...25)) { current, previous in
            let result = InsightsExtras().comparisons(current: current, previous: previous)
            let withAmount = Set((current + previous).compactMap { $0.money?.currency })
            #expect(result.map(\.currency) == withAmount.sorted())
            for row in result {
                #expect(row.current == Self.total(current, row.currency))
                #expect(row.previous == Self.total(previous, row.currency))
                #expect(row.difference == row.current - row.previous)
            }
        }
    }

    // MARK: Rankings (27.5, 27.14)

    @Test func topCategoriesAreTheFirstThreeByDescendingTotalWithAStableTieBreak() async {
        await propertyCheck(count: 500, input: Self.expense.array(of: 0...25), InsightsGen.query, Gen.int(in: 0...(CalendarFixtures.zones.count - 1))) {
            expenses, query, zone in
            let calendar = CalendarFixtures.calendar(CalendarFixtures.zones[zone])
            let snapshot = InsightsAggregator().aggregate(expenses: expenses, query: query, calendar: calendar)
            let top = InsightsExtras().topCategories(snapshot, limit: 3)
            #expect(Set(top.keys) == Set(snapshot.currencies.map(\.currency)))
            let matching = expenses.filter { expense in
                query.interval.containsHalfOpen(expense.paymentDate)
                    && (query.cardID == nil || expense.cardID == query.cardID)
                    && (query.categoryID == nil || expense.categoryID == query.categoryID)
            }
            for (currency, rows) in top {
                // Reference: group by category (uncategorized last on ties), sort, take three.
                var totals: [String: Decimal] = [:]
                for expense in matching {
                    guard let money = expense.money, money.currency == currency else { continue }
                    totals[expense.categoryID.map { "0" + $0.uuidString } ?? "1", default: 0] += money.amount
                }
                let expected = totals.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.prefix(3)
                #expect(rows.count == expected.count)
                #expect(rows.map(\.total) == expected.map(\.value))
                #expect(rows.count <= 3)
            }
        }
    }

    @Test func topMerchantsAreTheFirstFiveByDescendingTotalAndNeverExceedTheCurrencyTotal() async {
        await propertyCheck(count: 500, input: Self.expense.array(of: 0...40), InsightsGen.query) { expenses, query in
            Self.checkTopMerchants(expenses, query)
        }
    }

    @Test func merchantsWithEqualTotalsAreOrderedByNormalizedName() async {
        await propertyCheck(count: 500, input: Self.tiedExpense.array(of: 0...40), InsightsGen.query) { expenses, query in
            Self.checkTopMerchants(expenses, query)
        }
    }

    private static func checkTopMerchants(_ expenses: [ExpenseSnapshot], _ query: InsightsQuery) {
            let result = InsightsExtras().topMerchants(expenses, query: query, limit: 5)
            let matching = expenses.filter { expense in
                query.interval.containsHalfOpen(expense.paymentDate)
                    && (query.cardID == nil || expense.cardID == query.cardID)
                    && (query.categoryID == nil || expense.categoryID == query.categoryID)
            }
            for (currency, rows) in result {
                // Reference groups, built the long way.
                var totals: [String: (total: Decimal, count: Int, latest: ExpenseSnapshot)] = [:]
                for expense in matching {
                    guard let money = expense.money, money.currency == currency, let merchant = expense.merchant else { continue }
                    let key = TextNormalizer.walletOrMerchant(merchant)
                    if key.isEmpty { continue }
                    let old = totals[key]
                    var latest = old?.latest ?? expense
                    if expense.paymentDate > latest.paymentDate
                        || (expense.paymentDate == latest.paymentDate && expense.id.uuidString > latest.id.uuidString) {
                        latest = expense
                    }
                    totals[key] = ((old?.total ?? 0) + money.amount, (old?.count ?? 0) + 1, latest)
                }
                let expected = totals.sorted { $0.value.total != $1.value.total ? $0.value.total > $1.value.total : $0.key < $1.key }
                    .prefix(5)
                #expect(rows.map(\.normalized) == expected.map(\.key))
                #expect(rows.map(\.total) == expected.map(\.value.total))
                #expect(rows.map(\.count) == expected.map(\.value.count))
                #expect(rows.map(\.label) == expected.map { TextNormalizer.collapseWhitespace($0.value.latest.merchant ?? "") })
                #expect(rows.count <= 5)
                // Merchant totals add up to at most the currency total (payments without a merchant are left out).
                let sum = rows.reduce(Decimal(0)) { $0 + $1.total }
                let currencyTotal = matching.reduce(Decimal(0)) { $0 + ($1.money?.currency == currency ? $1.money!.amount : 0) }
                #expect(sum <= currencyTotal)
            }
    }

    // MARK: Average per day (27.15)

    @Test func theAverageIsTheTotalOverTheStartedLocalDays() async {
        await propertyCheck(
            count: 500, input: Gen.int(in: 0...5_000_000), Gen.int(in: CalendarFixtures.instantRange),
            Gen.int(in: 1...60), Gen.int(in: -3...70), Gen.int(in: 0...(CalendarFixtures.zones.count - 1))
        ) { cents, nowSeconds, lengthDays, startOffset, zone in
            let calendar = CalendarFixtures.calendar(CalendarFixtures.zones[zone])
            let now = Date(timeIntervalSince1970: TimeInterval(nowSeconds))
            let firstDay = calendar.startOfDay(for: now)
            // Periods always run from one local day start to another, so the generated ones do too. Adding days to
            // a day that began at 01:00 (Cairo skips midnight when its clocks change) would otherwise give a 01:00
            // start, an interval that touches two local days per day of length (CI run 52033184646).
            guard let shifted = calendar.date(byAdding: .day, value: startOffset - 30, to: firstDay),
                  let shiftedEnd = calendar.date(byAdding: .day, value: lengthDays, to: calendar.startOfDay(for: shifted)) else { return }
            let start = calendar.startOfDay(for: shifted), end = calendar.startOfDay(for: shiftedEnd)
            let interval = DateInterval(start: start, end: end)
            // Reference: walk the days with calendar arithmetic, back to each day's start. Adding a day to a day that
            // began at 01:00 (Cairo's clock-change day) keeps 01:00, which ran an hour late from then on and missed a
            // `now` at local midnight (input (0, 1841000400, 30, 1, 10), CI run 52506223119).
            var days = 0
            var cursor = start
            while cursor < end {
                if cursor <= now { days += 1 }
                cursor = calendar.startOfDay(for: calendar.date(byAdding: .day, value: 1, to: cursor)!)
            }
            let total = Decimal(sign: .plus, exponent: -2, significand: Decimal(cents))
            let average = InsightsExtras().averagePerDay(total: total, interval: interval, now: now, calendar: calendar)
            #expect(average == total / Decimal(max(1, days)))
            #expect(InsightsExtras().startedDays(of: interval, now: now, calendar: calendar) == max(1, days))
        }
    }

    /// The case CI run 52506223119 found: in Cairo the clock-change day of 2028 starts at 01:00, and a `now` at
    /// local midnight 30 days into the period still counts its own day.
    @Test func aDayAfterAClockChangeThatStartsAtOneStillCountsItsMidnight() throws {
        let calendar = CalendarFixtures.calendar("Africa/Cairo")
        let now = Date(timeIntervalSince1970: 1_841_000_400)   // 2028-05-04 00:00 in Cairo
        let start = calendar.startOfDay(for: try #require(calendar.date(byAdding: .day, value: -29, to: now)))
        let end = calendar.startOfDay(for: try #require(calendar.date(byAdding: .day, value: 30, to: start)))
        #expect(InsightsExtras().startedDays(of: DateInterval(start: start, end: end), now: now, calendar: calendar) == 30)
    }

    // MARK: Preceding period (27.16)

    private static let named: [ExpensePeriod] = [.today, .yesterday, .thisWeek, .lastWeek, .thisMonth, .lastMonth, .thisYear]

    @Test func thePrecedingPeriodEndsWhereTheSelectedOneStartsAndIsOfTheSameKind() async {
        await propertyCheck(
            count: 500, input: Gen.int(in: 0...(Self.named.count - 1)), Gen.int(in: CalendarFixtures.instantRange),
            Gen.int(in: 0...(CalendarFixtures.zones.count - 1)), Gen.int(in: 1...7)
        ) { index, nowSeconds, zone, firstWeekday in
            let calendar = CalendarFixtures.calendar(CalendarFixtures.zones[zone], firstWeekday: firstWeekday)
            let now = Date(timeIntervalSince1970: TimeInterval(nowSeconds))
            let period = Self.named[index]
            guard let current = try? PeriodResolver().interval(for: period, now: now, calendar: calendar),
                  let before = try? PeriodResolver().preceding(period, now: now, calendar: calendar) else {
                Issue.record("could not resolve \(period)"); return
            }
            #expect(before.end == current.start)
            // One whole calendar unit of the same kind as the selected period.
            let unit: Calendar.Component = switch period {
            case .today, .yesterday: .day
            case .thisWeek, .lastWeek: .weekOfYear
            case .thisMonth, .lastMonth: .month
            default: .year
            }
            let whole = calendar.dateInterval(of: unit, for: before.start)
            #expect(whole == before)
            // The named pairs agree with the resolver's own names.
            switch period {
            case .today: #expect(before == (try? PeriodResolver().interval(for: .yesterday, now: now, calendar: calendar)))
            case .thisWeek: #expect(before == (try? PeriodResolver().interval(for: .lastWeek, now: now, calendar: calendar)))
            case .thisMonth: #expect(before == (try? PeriodResolver().interval(for: .lastMonth, now: now, calendar: calendar)))
            default: break
            }
        }
    }

    @Test func aCustomRangeGetsTheSameNumberOfLocalDaysEndingAtItsStart() async {
        await propertyCheck(
            count: 500, input: Gen.int(in: CalendarFixtures.instantRange), Gen.int(in: 0...120), Gen.int(in: 0...(CalendarFixtures.zones.count - 1))
        ) { startSeconds, lengthDays, zone in
            let calendar = CalendarFixtures.calendar(CalendarFixtures.zones[zone])
            let first = Date(timeIntervalSince1970: TimeInterval(startSeconds))
            guard let last = calendar.date(byAdding: .day, value: lengthDays, to: first) else { return }
            let period = ExpensePeriod.custom(start: first, end: last)
            guard let current = try? PeriodResolver().interval(for: period, now: first, calendar: calendar),
                  let before = try? PeriodResolver().preceding(period, now: first, calendar: calendar) else {
                Issue.record("could not resolve the custom range"); return
            }
            #expect(before.end == current.start)
            let extras = InsightsExtras()
            let currentDays = extras.startedDays(of: current, now: current.end, calendar: calendar)
            let beforeDays = extras.startedDays(of: before, now: before.end, calendar: calendar)
            #expect(beforeDays == currentDays)
        }
    }

    @Test func aReversedCustomRangeStillThrows() {
        let calendar = CalendarFixtures.calendar("UTC")
        let late = CalendarFixtures.date(2026, 3, 9, in: calendar)
        let early = CalendarFixtures.date(2026, 3, 1, in: calendar)
        #expect(throws: PeriodError.reversedCustomRange) {
            try PeriodResolver().preceding(.custom(start: late, end: early), now: late, calendar: calendar)
        }
    }
}
