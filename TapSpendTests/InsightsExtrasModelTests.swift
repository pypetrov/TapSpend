import ExpenseCore
import Foundation
import Testing
@testable import TapSpend

/// Requirements 27.14 to 27.16: the Insights tab's average per day, change from the preceding period and top
/// merchants, through the model that feeds it, on a real store.
@MainActor
@Suite("Insights extras model")
struct InsightsExtrasModelTests {
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()
    private static let day: TimeInterval = 86_400
    /// A noon, so a day's offset moves the payment to the same time on another day.
    private static let noon = Date(timeIntervalSince1970: TimeInterval(1_800_000_000 - 1_800_000_000 % 86_400 + 12 * 3_600))
    /// Six local days up to and including the day of `noon`, as a period that is still running.
    private static var current: InsightsQuery {
        let start = calendar.startOfDay(for: noon.addingTimeInterval(-5 * day))
        return InsightsQuery(interval: DateInterval(start: start, end: start.addingTimeInterval(10 * day)))
    }
    private static var preceding: DateInterval {
        DateInterval(start: current.interval.start.addingTimeInterval(-10 * day), end: current.interval.start)
    }

    private func withModel(_ body: (InsightsModel, CategoryFixture) async throws -> Void) async throws {
        let fixture = try await CategoryFixture.make()
        defer { fixture.destroy() }
        let model = InsightsModel(
            store: fixture.repository, calendar: Self.calendar, locale: Locale(identifier: "en_US"), now: { Self.noon })
        try await body(model, fixture)
    }

    private func pay(_ fixture: CategoryFixture, _ amount: String, _ merchant: String?, daysAgo: Double,
                     currency: String = "") async throws {
        _ = try await fixture.repository.capture(
            CapturedPaymentInput(amount: amount + currency, merchant: merchant),
            at: Self.noon.addingTimeInterval(-daysAgo * Self.day), defaultCurrency: .eur)
    }

    @Test func eachCurrencyGetsItsAverageChangeAndTopMerchants() async throws {
        try await withModel { model, f in
            try await pay(f, "10.00", "Lidl", daysAgo: 0)
            try await pay(f, "5.00", "LIDL ", daysAgo: 1)
            try await pay(f, "20.00", "Billa", daysAgo: 2)
            try await pay(f, "7.00", "Lidl", daysAgo: 6)     // in the preceding period
            await model.reload(query: Self.current, preceding: Self.preceding)
            let section = try #require(model.sections.first)
            let extras = try #require(section.extras)
            // 35.00 over the six days that have started: 5.8333…
            #expect(extras.average == FigureText(label: "Average per day", value: "€5.83"))
            #expect(extras.change == ChangeText(direction: .more, text: "€28.00 more than the previous period"))
            #expect(extras.previous == FigureText(label: "Previous period", value: "€7.00"))
            #expect(extras.merchantRows.map(\.title) == ["Billa", "Lidl"])
            #expect(extras.merchantRows.map(\.amountText) == ["€20.00", "€15.00"])
            #expect(extras.merchantRows.map(\.countText) == ["1 expense", "2 expenses"])
        }
    }

    @Test func aFallAndNoChangeAreWordedAsSuch() async throws {
        try await withModel { model, f in
            try await pay(f, "10.00", "Lidl", daysAgo: 1)
            try await pay(f, "30.00", "Lidl", daysAgo: 7)
            await model.reload(query: Self.current, preceding: Self.preceding)
            #expect(model.sections.first?.extras?.change == ChangeText(direction: .less, text: "€20.00 less than the previous period"))
            try await pay(f, "20.00", "Lidl", daysAgo: 2)
            await model.reload(query: Self.current, preceding: Self.preceding)
            #expect(model.sections.first?.extras?.change == ChangeText(direction: .same, text: "Same as the previous period"))
        }
    }

    @Test func aPeriodWithoutAPrecedingOneHasNoExtras() async throws {
        try await withModel { model, f in
            try await pay(f, "10.00", "Lidl", daysAgo: 1)
            await model.reload(query: Self.current)
            #expect(model.sections.first != nil)
            #expect(model.sections.first?.extras == nil)
        }
    }

    @Test func paymentsWithoutAMerchantOrAnAmountAreNotRankedAndCurrenciesStaySeparate() async throws {
        try await withModel { model, f in
            try await pay(f, "10.00", nil, daysAgo: 1)
            try await pay(f, "$4.00", "Shell", daysAgo: 1)
            try await pay(f, "abc", "Lidl", daysAgo: 1)
            await model.reload(query: Self.current, preceding: Self.preceding)
            let sections = Dictionary(uniqueKeysWithValues: model.sections.map { ($0.currency.rawValue, $0) })
            #expect(Set(sections.keys) == ["EUR", "USD"])
            #expect(sections["EUR"]?.extras?.merchantRows.isEmpty == true)
            #expect(sections["USD"]?.extras?.merchantRows.map(\.title) == ["Shell"])
        }
    }

    @Test func theFilterModelResolvesThePrecedingPeriodOfTheSelectedOne() async throws {
        let fixture = try await CategoryFixture.make()
        defer { fixture.destroy() }
        let filter = OverviewFilterModel(store: fixture.repository, calendar: Self.calendar, now: { Self.noon })
        let preceding = try #require(filter.precedingInterval)
        #expect(preceding.end == filter.query.interval.start)
        filter.select(.yesterday)
        let before = try #require(filter.precedingInterval)
        #expect(before.end == filter.query.interval.start)
        #expect(before.duration == Self.day)
    }
}
