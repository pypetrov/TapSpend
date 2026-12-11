import Foundation
import Testing
@testable import ExpenseCore

private func resolve(_ period: ExpensePeriod, now: Date, _ calendar: Calendar) throws -> (start: String, end: String) {
    let interval = try PeriodResolver().interval(for: period, now: now, calendar: calendar)
    return (CalendarFixtures.text(interval.start, in: calendar), CalendarFixtures.text(interval.end, in: calendar))
}

@Suite("Period resolver")
struct PeriodResolverTests {
    // Wednesday 10 March 2027, mid-afternoon, in Sofia. Weeks start on Monday.
    private let sofia = CalendarFixtures.calendar("Europe/Sofia", firstWeekday: 2)
    private var now: Date { CalendarFixtures.date(2027, 3, 10, 15, 30, in: sofia) }

    @Test func namedPeriodsAroundAMidweekInstant() throws {
        #expect(try resolve(.today, now: now, sofia) == ("2027-03-10 00:00", "2027-03-11 00:00"))
        #expect(try resolve(.yesterday, now: now, sofia) == ("2027-03-09 00:00", "2027-03-10 00:00"))
        #expect(try resolve(.thisWeek, now: now, sofia) == ("2027-03-08 00:00", "2027-03-15 00:00"))
        #expect(try resolve(.lastWeek, now: now, sofia) == ("2027-03-01 00:00", "2027-03-08 00:00"))
        #expect(try resolve(.thisMonth, now: now, sofia) == ("2027-03-01 00:00", "2027-04-01 00:00"))
        #expect(try resolve(.lastMonth, now: now, sofia) == ("2027-02-01 00:00", "2027-03-01 00:00"))
        #expect(try resolve(.thisYear, now: now, sofia) == ("2027-01-01 00:00", "2028-01-01 00:00"))
    }

    @Test func weeksFollowTheCalendarsFirstWeekday() throws {
        let sundayStart = CalendarFixtures.calendar("Europe/Sofia", firstWeekday: 1)
        let instant = CalendarFixtures.date(2027, 3, 10, 15, 30, in: sundayStart)
        #expect(try resolve(.thisWeek, now: instant, sundayStart) == ("2027-03-07 00:00", "2027-03-14 00:00"))
        #expect(try resolve(.lastWeek, now: instant, sundayStart) == ("2027-02-28 00:00", "2027-03-07 00:00"))
        let saturdayStart = CalendarFixtures.calendar("Europe/Sofia", firstWeekday: 7)
        #expect(try resolve(.thisWeek, now: instant, saturdayStart) == ("2027-03-06 00:00", "2027-03-13 00:00"))
    }

    @Test func aMondayIsTheFirstDayOfItsOwnWeek() throws {
        let monday = CalendarFixtures.date(2027, 3, 8, 0, 0, in: sofia)
        #expect(try resolve(.thisWeek, now: monday, sofia).start == "2027-03-08 00:00")
        let sundayNight = CalendarFixtures.date(2027, 3, 14, 23, 59, in: sofia)
        #expect(try resolve(.thisWeek, now: sundayNight, sofia) == ("2027-03-08 00:00", "2027-03-15 00:00"))
    }

    @Test func monthAndYearBoundaries() throws {
        let newYearsDay = CalendarFixtures.date(2027, 1, 1, 0, 0, in: sofia)
        #expect(try resolve(.lastMonth, now: newYearsDay, sofia) == ("2026-12-01 00:00", "2027-01-01 00:00"))
        #expect(try resolve(.yesterday, now: newYearsDay, sofia) == ("2026-12-31 00:00", "2027-01-01 00:00"))
        let leapDay = CalendarFixtures.date(2028, 2, 29, 12, 0, in: sofia)
        #expect(try resolve(.thisMonth, now: leapDay, sofia) == ("2028-02-01 00:00", "2028-03-01 00:00"))
    }

    @Test func intervalsAreHalfOpen() throws {
        let interval = try PeriodResolver().interval(for: .today, now: now, calendar: sofia)
        #expect(interval.containsHalfOpen(interval.start))
        #expect(!interval.containsHalfOpen(interval.end))
        #expect(interval.containsHalfOpen(interval.end.addingTimeInterval(-1)))
        #expect(!interval.containsHalfOpen(interval.start.addingTimeInterval(-1)))
    }

    // Daylight saving: the day is 23 or 25 hours long and the boundaries stay at local midnight.
    @Test(arguments: [
        ("Europe/Sofia", 2027, 3, 28, 23.0), ("Europe/Sofia", 2027, 10, 31, 25.0),
        ("America/New_York", 2027, 3, 14, 23.0), ("America/New_York", 2027, 11, 7, 25.0),
        ("Australia/Lord_Howe", 2027, 4, 4, 24.5), ("Europe/Sofia", 2027, 6, 15, 24.0),
    ])
    func daylightSavingDaysKeepLocalMidnightBoundaries(zone: String, year: Int, month: Int, day: Int, hours: Double) throws {
        let calendar = CalendarFixtures.calendar(zone)
        let noon = CalendarFixtures.date(year, month, day, 12, 0, in: calendar)
        let interval = try PeriodResolver().interval(for: .today, now: noon, calendar: calendar)
        #expect(interval.duration == hours * 3600)
        #expect(calendar.startOfDay(for: interval.start) == interval.start)
        #expect(calendar.startOfDay(for: interval.end) == interval.end)
        #expect(try resolve(.today, now: noon, calendar).start.hasSuffix("00:00"))
    }

    @Test func aMidnightDaylightSavingGapStartsAtTheFirstRealInstant() throws {
        // Brazil's clocks used to jump from 00:00 to 01:00, so local midnight did not exist that day.
        let calendar = CalendarFixtures.calendar("America/Sao_Paulo")
        let noon = CalendarFixtures.date(2018, 11, 4, 12, 0, in: calendar)
        let interval = try PeriodResolver().interval(for: .today, now: noon, calendar: calendar)
        #expect(CalendarFixtures.text(interval.start, in: calendar) == "2018-11-04 01:00")
        #expect(interval.duration == 23 * 3600)
        #expect(try resolve(.yesterday, now: noon, calendar).end == "2018-11-04 01:00")
    }

    @Test func customRangesIncludeBothEndDays() throws {
        let start = CalendarFixtures.date(2027, 3, 5, 18, 45, in: sofia)
        let end = CalendarFixtures.date(2027, 3, 7, 6, 10, in: sofia)
        #expect(try resolve(.custom(start: start, end: end), now: now, sofia) == ("2027-03-05 00:00", "2027-03-08 00:00"))
        #expect(try resolve(.custom(start: start, end: start), now: now, sofia) == ("2027-03-05 00:00", "2027-03-06 00:00"))
    }

    @Test func aCustomRangeAcrossDaylightSavingEndsAtLocalMidnight() throws {
        let start = CalendarFixtures.date(2027, 3, 27, 10, 0, in: sofia)
        let end = CalendarFixtures.date(2027, 3, 28, 10, 0, in: sofia)
        let interval = try PeriodResolver().interval(for: .custom(start: start, end: end), now: now, calendar: sofia)
        #expect(CalendarFixtures.text(interval.end, in: sofia) == "2027-03-29 00:00")
        #expect(interval.duration == (24 + 23) * 3600)
    }

    @Test func reversedCustomRangesAreRejected() {
        let later = CalendarFixtures.date(2027, 3, 9, 10, 0, in: sofia)
        let earlier = CalendarFixtures.date(2027, 3, 8, 23, 0, in: sofia)
        #expect(throws: PeriodError.reversedCustomRange) {
            try PeriodResolver().interval(for: .custom(start: later, end: earlier), now: now, calendar: sofia)
        }
    }

    @Test func theLaunchDefaultIsThisMonthWithNoFilters() throws {
        let query = try InsightsQuery.launchDefault(now: now, calendar: sofia)
        #expect(CalendarFixtures.text(query.interval.start, in: sofia) == "2027-03-01 00:00")
        #expect(CalendarFixtures.text(query.interval.end, in: sofia) == "2027-04-01 00:00")
        #expect(query.cardID == nil)
        #expect(query.categoryID == nil)
    }
}
