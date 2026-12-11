import Foundation
import PropertyBased
import Testing
@testable import ExpenseCore

/// Feature: apple-pay-expense-tracker, Property 12: Period boundary and adjacency invariants.
/// Validates: Requirements 13.2, 13.3, 13.4, 13.5, 13.6, 13.7, 13.8.
@Suite("Property 12: period boundary and adjacency invariants")
struct PeriodPropertyTests {
    private static let calendarSpec = zip(Gen.int(in: 0...(CalendarFixtures.zones.count - 1)), Gen.int(in: 1...7), Gen.bool)

    private static func makeCalendar(_ spec: (Int, Int, Bool)) -> Calendar {
        var calendar = CalendarFixtures.calendar(CalendarFixtures.zones[spec.0], firstWeekday: spec.1)
        calendar.minimumDaysInFirstWeek = spec.2 ? 1 : 4
        return calendar
    }

    /// All the named-period invariants for one calendar and instant.
    static func checkNamedPeriods(calendar: Calendar, now: Date) throws {
        let resolver = PeriodResolver()
        func interval(_ period: ExpensePeriod) throws -> DateInterval { try resolver.interval(for: period, now: now, calendar: calendar) }

        let today = try interval(.today), yesterday = try interval(.yesterday)
        let thisWeek = try interval(.thisWeek), lastWeek = try interval(.lastWeek)
        let thisMonth = try interval(.thisMonth), lastMonth = try interval(.lastMonth)
        let thisYear = try interval(.thisYear)

        // Half-open, non-empty, and every boundary is the first instant of a local day (13.2, 13.3).
        for period in [today, yesterday, thisWeek, lastWeek, thisMonth, lastMonth, thisYear] {
            #expect(period.start < period.end)
            #expect(calendar.startOfDay(for: period.start) == period.start)
            #expect(calendar.startOfDay(for: period.end) == period.end)
        }

        // "This" periods contain now; the end instant itself belongs to the next period.
        for period in [today, thisWeek, thisMonth, thisYear] {
            #expect(period.containsHalfOpen(now))
            #expect(!period.containsHalfOpen(period.end))
        }

        // Adjacency (13.5, 13.6, 13.7).
        #expect(yesterday.end == today.start)
        #expect(lastWeek.end == thisWeek.start)
        #expect(lastMonth.end == thisMonth.start)

        // Day and week lengths in calendar days, not hours: count the local days between the boundaries.
        func days(_ period: DateInterval) -> Int {
            var count = 0
            var cursor = period.start
            while cursor < period.end {
                count += 1
                cursor = calendar.dateInterval(of: .day, for: cursor)!.end
            }
            return count
        }
        #expect(days(yesterday) == 1)
        #expect(days(thisWeek) == 7)
        #expect(days(lastWeek) == 7)

        // Weeks begin on the calendar's first weekday (13.4).
        #expect(calendar.component(.weekday, from: thisWeek.start) == calendar.firstWeekday)
        #expect(calendar.component(.weekday, from: lastWeek.start) == calendar.firstWeekday)

        // Months and years start on the first day of the month or year.
        for period in [thisMonth, lastMonth] {
            #expect(calendar.component(.day, from: period.start) == 1)
            #expect(calendar.component(.day, from: period.end) == 1)
        }
        #expect(calendar.component(.month, from: thisYear.start) == 1)
        #expect(calendar.component(.day, from: thisYear.start) == 1)
        #expect(calendar.component(.year, from: thisYear.end) == calendar.component(.year, from: thisYear.start) + 1)
    }

    @Test func namedPeriodsAreHalfOpenLocalMidnightRangesThatLineUp() async {
        await propertyCheck(count: 500, input: Self.calendarSpec, Gen.int(in: CalendarFixtures.instantRange)) { spec, seconds in
            try Self.checkNamedPeriods(calendar: Self.makeCalendar(spec), now: Date(timeIntervalSince1970: TimeInterval(seconds)))
        }
    }

    /// Instants right at the edges of days and weeks that sit next to a real clock change. Fixed
    /// 24-hour or 7-day arithmetic breaks here; calendar arithmetic does not.
    @Test func namedPeriodsStayCorrectAroundDaylightSavingTransitions() async {
        // Offsets from a transition: whole days either side, then a few moments around local midnight.
        let nudges = [0, 1, 1_799, 3_599, 3_600, 3_601, 7_199, 86_399, 86_400]
        await propertyCheck(
            count: 500,
            input: Self.calendarSpec, Gen.int(in: CalendarFixtures.instantRange),
            Gen.int(in: -9...9), Gen.int(in: 0...(nudges.count - 1)), Gen.int(in: 0...2)
        ) { spec, seconds, dayShift, nudgeIndex, anchor in
            let calendar = Self.makeCalendar(spec)
            let zone = calendar.timeZone
            let from = Date(timeIntervalSince1970: TimeInterval(seconds))
            // Zones without daylight saving (UTC, Asia/Tokyo...) just use the raw instant.
            let transition = zone.nextDaylightSavingTimeTransition(after: from) ?? from
            var now = calendar.date(byAdding: .day, value: dayShift, to: transition)!
            switch anchor {
            case 0: now = calendar.startOfDay(for: now).addingTimeInterval(TimeInterval(nudges[nudgeIndex]))
            case 1:
                // The first instant of the week containing that day, plus a nudge.
                let week = calendar.dateInterval(of: .weekOfYear, for: now)!
                now = week.start.addingTimeInterval(TimeInterval(nudges[nudgeIndex]))
            default: break
            }
            try Self.checkNamedPeriods(calendar: calendar, now: now)
        }
    }

    @Test func customRangesRunFromTheStartOfTheFirstDayToTheStartOfTheDayAfterTheLast() async {
        await propertyCheck(
            count: 500,
            input: Self.calendarSpec, Gen.int(in: CalendarFixtures.instantRange), Gen.int(in: 0...120), Gen.int(in: 0...86_399)
        ) { spec, seconds, extraDays, extraSeconds in
            let calendar = Self.makeCalendar(spec)
            let start = Date(timeIntervalSince1970: TimeInterval(seconds))
            let endDay = calendar.date(byAdding: .day, value: extraDays, to: start)!
            let end = endDay.addingTimeInterval(TimeInterval(extraSeconds % 3600))      // any instant on that day-ish
            let resolver = PeriodResolver()

            let interval = try resolver.interval(for: .custom(start: start, end: end), now: start, calendar: calendar)
            let firstDay = calendar.startOfDay(for: start)
            let lastDay = calendar.startOfDay(for: end)
            let dayAfterLast = calendar.startOfDay(for: calendar.date(byAdding: .day, value: 1, to: lastDay)!)

            #expect(interval.start == firstDay)
            #expect(interval.end == dayAfterLast)
            #expect(interval.start < interval.end)
            #expect(interval.containsHalfOpen(start) && interval.containsHalfOpen(end))
            #expect(!interval.containsHalfOpen(interval.end))
        }
    }

    @Test func aRangeWhoseStartDayIsAfterItsEndDayIsRejected() async {
        await propertyCheck(count: 300, input: Self.calendarSpec, Gen.int(in: CalendarFixtures.instantRange), Gen.int(in: 1...60)) { spec, seconds, days in
            let calendar = Self.makeCalendar(spec)
            let later = Date(timeIntervalSince1970: TimeInterval(seconds))
            let earlier = calendar.date(byAdding: .day, value: -days, to: later)!
            #expect(throws: PeriodError.reversedCustomRange) {
                try PeriodResolver().interval(for: .custom(start: later, end: earlier), now: later, calendar: calendar)
            }
        }
    }
}
