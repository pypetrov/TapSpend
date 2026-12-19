import ExpenseCore
import Foundation
import Testing
@testable import TapSpend

/// Requirements 13.1, 13.9, 14.1 and 14.13: the Overview's period, card and category filters and the
/// `InsightsQuery` they produce, with an injected calendar, time zone and clock.
@MainActor
@Suite("Overview filter model")
struct OverviewFilterModelTests {
    /// Options stand-in: these tests are about the filters, not the store.
    private struct NoOptions: FilterOptionsStoring {
        func categories() async throws -> [CategorySnapshot] { [] }
        func cards() async throws -> [CardSnapshot] { [] }
        func changes() -> AsyncStream<Void> { AsyncStream { $0.finish() } }
    }

    @MainActor
    private final class ManualClock {
        var now: Date
        init(_ now: Date) { self.now = now }
    }

    private static func calendar(_ zone: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: zone)!
        calendar.locale = Locale(identifier: "en_US")
        calendar.firstWeekday = 2
        calendar.minimumDaysInFirstWeek = 4
        return calendar
    }

    private static func local(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0, in calendar: Calendar) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    private let sofia = OverviewFilterModelTests.calendar("Europe/Sofia")

    private func makeModel(now: Date, calendar: Calendar? = nil) -> OverviewFilterModel {
        let clock = ManualClock(now)
        return OverviewFilterModel(store: NoOptions(), calendar: calendar ?? sofia, now: { clock.now })
    }

    /// Wednesday 18 March 2026, in the middle of a week and a month.
    private var wednesday: Date { Self.local(2026, 3, 18, 10, in: sofia) }

    // MARK: - Launch defaults (14.13)

    @Test func startsOnThisMonthWithAllCardsAndCategories() throws {
        let model = makeModel(now: wednesday)
        let expected = try InsightsQuery.launchDefault(now: wednesday, calendar: sofia)
        #expect(model.query == expected)
        #expect(model.period == .thisMonth)
        #expect(model.periodChoice == .thisMonth)
        #expect(model.cardID == nil && model.categoryID == nil)
        #expect(model.periodIssue == nil && !model.isEditingCustomRange)
    }

    // MARK: - Named periods (13.1)

    @Test func everyNamedPeriodResolvesToItsInterval() {
        let expected: [(PeriodChoice, (Int, Int, Int), (Int, Int, Int))] = [
            (.today, (2026, 3, 18), (2026, 3, 19)),
            (.yesterday, (2026, 3, 17), (2026, 3, 18)),
            (.thisWeek, (2026, 3, 16), (2026, 3, 23)),
            (.lastWeek, (2026, 3, 9), (2026, 3, 16)),
            (.thisMonth, (2026, 3, 1), (2026, 4, 1)),
            (.lastMonth, (2026, 2, 1), (2026, 3, 1)),
            (.thisYear, (2026, 1, 1), (2027, 1, 1)),
        ]
        for (choice, start, end) in expected {
            let model = makeModel(now: wednesday)
            model.select(choice)
            #expect(model.periodChoice == choice, "\(choice)")
            #expect(model.query.interval.start == Self.local(start.0, start.1, start.2, in: sofia), "\(choice) start")
            #expect(model.query.interval.end == Self.local(end.0, end.1, end.2, in: sofia), "\(choice) end")
            #expect(model.periodIssue == nil)
        }
    }

    @Test func theMenuOffersEveryNamedPeriodAndTheCustomRange() {
        #expect(PeriodChoice.allCases.count == 8)
        for choice in PeriodChoice.allCases {
            guard let period = choice.period else {
                #expect(choice == .custom)
                continue
            }
            #expect(PeriodChoice(period) == choice)
        }
    }

    @Test func aDaylightSavingDayIsTwentyThreeHoursAndStartsAtLocalMidnight() {
        // Sofia moves its clocks forward on Sunday 29 March 2026, so the day has 23 hours.
        let model = makeModel(now: Self.local(2026, 3, 29, 12, in: sofia))
        model.select(.today)
        #expect(model.query.interval.start == Self.local(2026, 3, 29, in: sofia))
        #expect(model.query.interval.end == Self.local(2026, 3, 30, in: sofia))
        #expect(model.query.interval.duration == 23 * 3_600)
    }

    @Test func theTimeZoneDecidesWhereTheDayBegins() {
        // The same instant is still Wednesday in New York and already Thursday in Sofia.
        let newYork = Self.calendar("America/New_York")
        let instant = Self.local(2026, 3, 18, 23, in: newYork)
        let inNewYork = makeModel(now: instant, calendar: newYork)
        let inSofia = makeModel(now: instant, calendar: sofia)
        inNewYork.select(.today)
        inSofia.select(.today)
        #expect(inNewYork.query.interval.start == Self.local(2026, 3, 18, in: newYork))
        #expect(inSofia.query.interval.start == Self.local(2026, 3, 19, in: sofia))
    }

    @Test func refreshingMovesThePeriodWithTheClock() {
        let clock = ManualClock(wednesday)
        let model = OverviewFilterModel(store: NoOptions(), calendar: sofia, now: { clock.now })
        model.select(.today)
        clock.now = Self.local(2026, 3, 19, 1, in: sofia)
        #expect(model.query.interval.start == Self.local(2026, 3, 18, in: sofia))
        model.refreshPeriod()
        #expect(model.query.interval.start == Self.local(2026, 3, 19, in: sofia))
        #expect(model.period == .today)
    }

    // MARK: - Custom range (13.1, 13.9)

    @Test func theCustomChoiceOpensTheSheetAndChangesNothingYet() {
        let model = makeModel(now: wednesday)
        let before = model.query
        model.select(.custom)
        #expect(model.isEditingCustomRange)
        #expect(model.period == .thisMonth)
        #expect(model.query == before)
        // A new range starts on today.
        #expect(model.draftStart == wednesday && model.draftEnd == wednesday)
    }

    @Test func theUITestDatesStartReversedAndAreRefused() {
        let clock = ManualClock(wednesday)
        let model = OverviewFilterModel(store: NoOptions(), calendar: sofia, now: { clock.now }, newRangeDates: .reversed)
        model.select(.custom)
        #expect(model.draftStart == wednesday)
        #expect(model.draftEnd == Self.local(2026, 3, 17, 10, in: sofia))
        model.applyCustomRange()
        #expect(model.periodIssue == .reversedDates && model.period == .thisMonth)
    }

    @Test func aValidCustomRangeIncludesBothDaysAndClosesTheSheet() {
        let model = makeModel(now: wednesday)
        model.select(.custom)
        model.draftStart = Self.local(2026, 3, 5, 15, in: sofia)
        model.draftEnd = Self.local(2026, 3, 9, 8, in: sofia)
        model.applyCustomRange()
        #expect(model.periodChoice == .custom)
        #expect(model.query.interval.start == Self.local(2026, 3, 5, in: sofia))
        #expect(model.query.interval.end == Self.local(2026, 3, 10, in: sofia))
        #expect(model.periodIssue == nil && !model.isEditingCustomRange)
        #expect(model.customRangeLabel?.isEmpty == false)
    }

    @Test func aReversedCustomRangeKeepsThePreviousPeriodAndShowsAMessage() {
        let model = makeModel(now: wednesday)
        model.select(.lastMonth)
        let before = model.query
        model.select(.custom)
        model.draftStart = Self.local(2026, 3, 9, in: sofia)
        model.draftEnd = Self.local(2026, 3, 5, in: sofia)
        model.applyCustomRange()
        #expect(model.period == .lastMonth)
        #expect(model.query == before)
        #expect(model.periodIssue == .reversedDates)
        #expect(model.isEditingCustomRange)
    }

    @Test func correctingTheDatesAcceptsTheRangeAndClearsTheMessage() {
        let model = makeModel(now: wednesday)
        model.select(.custom)
        model.draftStart = Self.local(2026, 3, 9, in: sofia)
        model.draftEnd = Self.local(2026, 3, 5, in: sofia)
        model.applyCustomRange()
        model.draftEnd = Self.local(2026, 3, 9, in: sofia)
        model.applyCustomRange()
        #expect(model.periodIssue == nil)
        #expect(model.periodChoice == .custom)
        #expect(model.query.interval.duration == 24 * 3_600)
    }

    @Test func cancellingTheSheetKeepsThePeriodAndClearsTheMessage() {
        let model = makeModel(now: wednesday)
        model.select(.custom)
        model.draftStart = Self.local(2026, 3, 9, in: sofia)
        model.draftEnd = Self.local(2026, 3, 5, in: sofia)
        model.applyCustomRange()
        model.cancelCustomRange()
        #expect(model.period == .thisMonth)
        #expect(model.periodIssue == nil && !model.isEditingCustomRange)
    }

    @Test func reopeningTheSheetStartsFromTheCurrentCustomRange() {
        let model = makeModel(now: wednesday)
        let start = Self.local(2026, 3, 5, in: sofia)
        let end = Self.local(2026, 3, 9, in: sofia)
        model.select(.custom)
        model.draftStart = start
        model.draftEnd = end
        model.applyCustomRange()
        model.select(.custom)
        #expect(model.draftStart == start && model.draftEnd == end)
    }

    // MARK: - Card and category (14.1)

    @Test func cardAndCategoryMapIntoTheQueryAndAllClearsThem() {
        let model = makeModel(now: wednesday)
        let card = UUID()
        let category = UUID()
        model.selectCard(card)
        model.selectCategory(category)
        #expect(model.query.cardID == card && model.query.categoryID == category)
        model.selectCard(nil)
        #expect(model.query.cardID == nil && model.query.categoryID == category)
        model.selectCategory(nil)
        #expect(model.query.categoryID == nil)
    }

    @Test func changingThePeriodKeepsTheCardAndCategory() {
        let model = makeModel(now: wednesday)
        let card = UUID()
        let category = UUID()
        model.selectCard(card)
        model.selectCategory(category)
        model.select(.lastWeek)
        #expect(model.query.cardID == card && model.query.categoryID == category)
    }

    // MARK: - Wording

    @Test func everyFilterKeyResolvesToRealText() {
        for key in OverviewFilterText.catalogKeys {
            let value = Bundle.main.localizedString(forKey: key, value: "MISSING", table: nil)
            #expect(value != "MISSING" && value != key, "\(key)")
        }
    }
}
