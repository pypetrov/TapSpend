import ExpenseCore
import Foundation
import Testing
@testable import TapSpend

/// Requirements 32.2 to 32.4, 32.9 to 32.14 and 27.16: the Spending_Pace_Section of each currency, through the model
/// and presenter that feed the Insights tab, on a real store.
@MainActor
@Suite("Spending pace model")
struct SpendingPaceModelTests {
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()
    private static let day: TimeInterval = 86_400
    /// Friday 15 January 2027, 12:00 UTC.
    private static let noon = Date(timeIntervalSince1970: TimeInterval(1_800_000_000 - 1_800_000_000 % 86_400 + 12 * 3_600))
    /// Ten local days from 10 January; the day of `noon` is the sixth.
    private static var current: InsightsQuery {
        let start = calendar.startOfDay(for: noon.addingTimeInterval(-5 * day))
        return InsightsQuery(interval: DateInterval(start: start, end: start.addingTimeInterval(10 * day)))
    }
    private static var preceding: DateInterval {
        DateInterval(start: current.interval.start.addingTimeInterval(-10 * day), end: current.interval.start)
    }

    private func withModel(now: Date = SpendingPaceModelTests.noon, _ body: (InsightsModel, CategoryFixture) async throws -> Void) async throws {
        let fixture = try await CategoryFixture.make()
        defer { fixture.destroy() }
        let model = InsightsModel(store: fixture.repository, calendar: Self.calendar, locale: Locale(identifier: "en_US"), now: { now })
        try await body(model, fixture)
    }
    private func pay(_ fixture: CategoryFixture, _ amount: String, at date: Date) async throws {
        _ = try await fixture.repository.capture(CapturedPaymentInput(amount: amount, merchant: "Pace"), at: date, defaultCurrency: .eur)
    }

    @Test func aCurrentPeriodShowsThePaceAndTheChartInsteadOfTheChangeLine() async throws {
        try await withModel { model, f in
            try await pay(f, "10.00", at: Self.noon)
            try await pay(f, "5.00", at: Self.noon.addingTimeInterval(-Self.day))
            try await pay(f, "20.00", at: Self.noon.addingTimeInterval(-2 * Self.day))
            try await pay(f, "7.00", at: Self.noon.addingTimeInterval(-6 * Self.day))   // the preceding period's last day
            await model.reload(query: Self.current, preceding: Self.preceding, isCurrentPeriod: true)
            let pace = try #require(model.sections.first?.pace)
            #expect(pace.spent == FigureText(label: "Spent so far", value: "€35.00"))
            // 35 × 10 ÷ 6 = 58.333…
            #expect(pace.projection == FigureText(label: "Projected total", value: "€58.33"))
            #expect(pace.previous == FigureText(label: "Previous period", value: "€7.00"))
            #expect(pace.projectionChange == ChangeText(direction: .more, text: "Projected €51.33 more than the previous period"))
            // By the sixth day the preceding period had spent nothing; its 7.00 is on its tenth day (32.12).
            #expect(pace.samePoint == ChangeText(direction: .more, text: "€35.00 more than at this point of the previous period"))
            let chart = pace.chart
            #expect(chart.periodDays == 10 && chart.todayIndex == 6 && !chart.labelsMonths)
            #expect(chart.current.count == 6 && chart.previous.count == 10)
            #expect(chart.axisLabels.map(\.text) == ["10", "11", "12", "13", "14", "15", "16", "17", "18", "19"])
            #expect(chart.projection.map(\.dayIndex) == [6, 10] && chart.projection.last?.plotValue == 58.33)
            #expect(chart.readouts.count == 10)
            #expect(chart.spokenReadout(day: 6) == "January 15: €35.00 so far, €0.00 by the same day of the previous period")
            #expect(chart.spokenReadout(day: 10) == "January 19: €7.00 by the same day of the previous period")
        }
    }

    /// 32.7: the change is taken from the projection as shown, so the figures on screen agree. On the fourth of
    /// ten days 1.01 projects to exactly 2.525, shown as 2.53; formatting the exact change would round it to 2.52.
    @Test func theProjectionChangeUsesTheShownProjection() async throws {
        try await withModel(now: Self.noon.addingTimeInterval(-2 * Self.day)) { model, f in
            try await pay(f, "1.01", at: Self.noon.addingTimeInterval(-2 * Self.day))
            await model.reload(query: Self.current, preceding: Self.preceding, isCurrentPeriod: true)
            let pace = try #require(model.sections.first?.pace)
            #expect(pace.projection.value == "€2.53")
            #expect(pace.projectionChange.text == "Projected €2.53 more than the previous period")
        }
    }

    @Test func anotherPeriodHasNoPaceAndKeepsTheChangeLine() async throws {
        try await withModel { model, f in
            try await pay(f, "10.00", at: Self.noon)
            await model.reload(query: Self.current, preceding: Self.preceding, isCurrentPeriod: false)
            let section = try #require(model.sections.first)
            #expect(section.pace == nil)
            #expect(section.extras?.change.text == "€10.00 more than the previous period")
        }
    }

    @Test func eachCurrencyHasItsOwnPace() async throws {
        try await withModel { model, f in
            try await pay(f, "10.00", at: Self.noon)
            try await pay(f, "$6.00", at: Self.noon)
            await model.reload(query: Self.current, preceding: Self.preceding, isCurrentPeriod: true)
            let paces = Dictionary(uniqueKeysWithValues: model.sections.map { ($0.currency.rawValue, $0.pace?.spent.value) })
            #expect(paces == ["EUR": "€10.00", "USD": "$6.00"])
        }
    }

    @Test func aYearIsLabelledByMonthWithDailyPoints() async throws {
        try await withModel { model, f in
            try await pay(f, "10.00", at: Self.noon)
            let resolver = PeriodResolver()
            let year = try resolver.interval(for: .thisYear, now: Self.noon, calendar: Self.calendar)
            let before = try resolver.preceding(.thisYear, now: Self.noon, calendar: Self.calendar)
            await model.reload(query: InsightsQuery(interval: year), preceding: before, isCurrentPeriod: true)
            let chart = try #require(model.sections.first?.pace?.chart)
            #expect(chart.labelsMonths && chart.periodDays == 365 && chart.todayIndex == 15)
            #expect(chart.axisLabels.map(\.text).first == "Jan" && chart.axisLabels.count == 12)
            #expect(chart.axisLabels.map(\.dayIndex).prefix(3) == [1, 32, 60])
            #expect(chart.current.count == 15 && chart.previous.count == 365)
        }
    }

    @Test func aShorterPrecedingMonthIsComparedThroughItsLastDay() async throws {
        let marchEnd = Self.calendar.date(from: DateComponents(year: 2027, month: 3, day: 31, hour: 12))!
        try await withModel(now: marchEnd) { model, f in
            try await pay(f, "4.00", at: Self.calendar.date(from: DateComponents(year: 2027, month: 2, day: 28, hour: 9))!)
            try await pay(f, "10.00", at: marchEnd)
            let resolver = PeriodResolver()
            let march = try resolver.interval(for: .thisMonth, now: marchEnd, calendar: Self.calendar)
            let february = try resolver.preceding(.thisMonth, now: marchEnd, calendar: Self.calendar)
            await model.reload(query: InsightsQuery(interval: march), preceding: february, isCurrentPeriod: true)
            let pace = try #require(model.sections.first?.pace)
            #expect(pace.samePoint.text == "€6.00 more than at this point of the previous period")
            #expect(pace.chart.spokenReadout(day: 31) == "March 31: €10.00 so far, €4.00 by the same day of the previous period")
            // On the last day the projection is what was spent.
            #expect(pace.projection.value == "€10.00")
        }
    }
}
