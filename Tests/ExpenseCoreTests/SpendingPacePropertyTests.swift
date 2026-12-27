import Foundation
import PropertyBased
import Testing
@testable import ExpenseCore

/// The calendars, Current_Periods and instants both pace properties draw from. The instant is often moved to the
/// first or the last second of its period, where off-by-one day counts show.
enum PaceGen {
    static let periods: [ExpensePeriod] = [.today, .thisWeek, .thisMonth, .thisYear]
    static let currencies: [CurrencyCode] = [.eur, .jpy]

    /// A calendar, a period kind, its interval and an instant inside it.
    static func moment(zone: Int, firstWeekday: Int, period: Int, seconds: Int, edge: Int) throws
        -> (calendar: Calendar, kind: ExpensePeriod, interval: DateInterval, now: Date) {
        let calendar = CalendarFixtures.calendar(CalendarFixtures.zones[zone], firstWeekday: firstWeekday)
        let kind = periods[period]
        let random = Date(timeIntervalSince1970: TimeInterval(seconds))
        let interval = try PeriodResolver().interval(for: kind, now: random, calendar: calendar)
        let now: Date = switch edge {
        case 0: interval.start
        case 1: interval.end.addingTimeInterval(-1)
        default: random
        }
        return (calendar, kind, interval, now)
    }

    /// Local day starts found by adding days, a different walk from the calculator's boundary stepping.
    static func referenceDays(_ interval: DateInterval, calendar: Calendar) -> [Date] {
        var days: [Date] = []
        var offset = 0
        while let day = calendar.date(byAdding: .day, value: offset, to: interval.start), day < interval.end {
            days.append(calendar.startOfDay(for: day))
            offset += 1
        }
        return days
    }

    static func minor(_ units: Int, _ currency: CurrencyCode) -> Decimal {
        Decimal(sign: .plus, exponent: -CurrencyMetadata.fractionDigits(for: currency), significand: Decimal(units))
    }
}

/// Feature: apple-pay-expense-tracker, Property 25: Spending pace arithmetic.
/// Validates: Requirements 32.2, 32.3, 32.5, 32.7, 32.8.
@Suite("Property 25: spending pace arithmetic")
struct SpendingPacePropertyTests {
    @Test func theProjectionAndTheDailyAllowanceMatchAnIntegerMinorUnitReference() async {
        await propertyCheck(
            count: 500,
            input: zip(Gen.int(in: 0...(CalendarFixtures.zones.count - 1)), Gen.int(in: 1...7), Gen.int(in: 0...3)),
            Gen.int(in: CalendarFixtures.instantRange), Gen.int(in: 0...2),
            zip(Gen.int(in: 0...1), Gen.int(in: 0...2_000_000), Gen.int(in: 0...4), Gen.int(in: 0...2_000_000))
        ) { calendarSpec, seconds, edge, money in
            let (zone, weekday, periodIndex) = calendarSpec
            let (currencyIndex, spentUnits, limitMode, limitUnits) = money
            let (calendar, _, interval, now) = try PaceGen.moment(
                zone: zone, firstWeekday: weekday, period: periodIndex, seconds: seconds, edge: edge)
            let currency = PaceGen.currencies[currencyIndex]
            // The limit: none, any, exactly spent, one minor unit below or above spent.
            let limitMinor: Int? = switch limitMode {
            case 0: nil
            case 1: limitUnits
            case 2: spentUnits
            case 3: max(spentUnits - 1, 0)
            default: spentUnits + 1
            }
            let spent = PaceGen.minor(spentUnits, currency)
            let pace = SpendingPaceCalculator().pace(
                currency: currency, spent: spent, previousTotal: 0, interval: interval, now: now, calendar: calendar,
                limit: limitMinor.map { PaceGen.minor($0, currency) })

            // Days: a daylight-saving day is one day, and today is counted (32.8).
            let days = PaceGen.referenceDays(interval, calendar: calendar)
            let elapsed = days.filter { $0 <= now }.count
            #expect(pace.periodDays == days.count && pace.elapsedDays == elapsed)
            #expect((1...pace.periodDays).contains(pace.elapsedDays))

            // Projection: spent × days ÷ elapsed in minor units, half-up (32.3, 32.7).
            let projectedMinor = (2 * spentUnits * days.count + elapsed) / (2 * elapsed)
            #expect(pace.displayedProjection == PaceGen.minor(projectedMinor, currency), "\(spentUnits) × \(days.count) ÷ \(elapsed)")
            #expect(pace.projected >= spent)
            if elapsed == days.count { #expect(pace.projected == spent) }

            // Allowance: the largest per-day amount whose total over the days left fits what is left (32.5).
            if let limitMinor {
                let left = max(limitMinor - spentUnits, 0)
                let remainingDays = days.count - elapsed + 1
                #expect(pace.remainingDays == remainingDays)
                #expect(pace.displayedRemainingPerDay == PaceGen.minor(left / remainingDays, currency))
                if spentUnits >= limitMinor { #expect(pace.displayedRemainingPerDay == 0) }
            } else {
                #expect(pace.remainingPerDay == nil)
            }
        }
    }
}

/// Feature: apple-pay-expense-tracker, Property 30: Cumulative pace series.
/// Validates: Requirements 32.10, 32.11, 32.12.
@Suite("Property 30: cumulative pace series")
struct CumulativePacePropertyTests {
    /// An expense as a position from two days before the preceding period to two days after the selected one, an
    /// amount in minor units (0 means no amount), and a currency.
    private static let expense = zip(Gen.int(in: 0...100_000), Gen.int(in: 0...50_000), Gen.int(in: 0...1))

    @Test func runningTotalsAndTheSamePointDifferenceMatchADailyMinorUnitReference() async {
        await propertyCheck(
            count: 500,
            input: zip(Gen.int(in: 0...(CalendarFixtures.zones.count - 1)), Gen.int(in: 1...7), Gen.int(in: 0...3)),
            Gen.int(in: CalendarFixtures.instantRange), Gen.int(in: 0...2), Self.expense.array(of: 0...30)
        ) { calendarSpec, seconds, edge, generated in
            let (zone, weekday, periodIndex) = calendarSpec
            let (calendar, kind, interval, now) = try PaceGen.moment(
                zone: zone, firstWeekday: weekday, period: periodIndex, seconds: seconds, edge: edge)
            let preceding = try PeriodResolver().preceding(kind, now: now, calendar: calendar)
            let from = preceding.start.addingTimeInterval(-2 * 86_400)
            let span = interval.end.addingTimeInterval(2 * 86_400).timeIntervalSince(from)
            let expenses = generated.map { position, units, currencyIndex in
                ExpenseSnapshot(
                    money: units == 0 ? nil : Money(amount: PaceGen.minor(units, PaceGen.currencies[currencyIndex]),
                                                    currency: PaceGen.currencies[currencyIndex]),
                    paymentDate: from.addingTimeInterval((span * Double(position) / 100_000).rounded(.down)))
            }
            let currency = CurrencyCode.eur
            let series = SpendingPaceCalculator().cumulative(
                expenses: expenses, currency: currency, interval: interval, preceding: preceding, now: now, calendar: calendar)

            // The reference: integer minor units summed per local day, then running.
            func reference(_ period: DateInterval) -> [Int] {
                let days = PaceGen.referenceDays(period, calendar: calendar)
                var totals = [Int](repeating: 0, count: days.count)
                for (index, item) in generated.enumerated() where item.1 > 0 && PaceGen.currencies[item.2] == currency {
                    let date = expenses[index].paymentDate
                    guard period.containsHalfOpen(date), let day = days.firstIndex(of: calendar.startOfDay(for: date)) else { continue }
                    totals[day] += item.1
                }
                var running = 0
                return totals.map { running += $0; return running }
            }
            let elapsed = PaceGen.referenceDays(interval, calendar: calendar).filter { $0 <= now }.count
            let current = Array(reference(interval).prefix(elapsed))
            let previous = reference(preceding)
            #expect(series.current.map(\.runningTotal) == current.map { PaceGen.minor($0, currency) })
            #expect(series.previous.map(\.runningTotal) == previous.map { PaceGen.minor($0, currency) })
            #expect(series.current.map(\.dayIndex) == Array(1...max(elapsed, 1)).prefix(current.count).map { $0 })
            // The current series ends today with what was spent so far; the preceding one with its whole total.
            let spentSoFar = expenses.filter { $0.money?.currency == currency && $0.paymentDate >= interval.start && $0.paymentDate < interval.end
                && calendar.startOfDay(for: $0.paymentDate) <= now }
                .reduce(Decimal(0)) { $0 + ($1.money?.amount ?? 0) }
            #expect(series.current.last?.runningTotal == spentSoFar)
            // Same point: today's running total against the same day of the preceding period, or its last day (32.12).
            let sameDay = previous.isEmpty ? 0 : previous[min(current.count, previous.count) - 1]
            #expect(series.samePointDifference == PaceGen.minor((current.last ?? 0) - sameDay, currency))
            #expect(zip(series.current, series.current.dropFirst()).allSatisfy { $0.runningTotal <= $1.runningTotal })
        }
    }
}
