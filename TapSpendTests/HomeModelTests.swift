import ExpenseCore
import Foundation
import Testing
@testable import TapSpend

/// Requirements 27.3, 27.5 and 27.6 through Home's model, on a real store with a fixed clock.
@MainActor
@Suite("Home model")
struct HomeModelTests {
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()
    /// 2027-03-15 12:00 UTC.
    private static let now = Date(timeIntervalSince1970: 1_805_112_000)
    private static func date(_ month: Int, _ day: Int, year: Int = 2027) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    private func withModel(_ body: (HomeModel, CategoryFixture) async throws -> Void) async throws {
        let fixture = try await CategoryFixture.make()
        defer { fixture.destroy() }
        let model = HomeModel(store: fixture.repository, calendar: Self.calendar, locale: Locale(identifier: "en_US"), now: { Self.now })
        try await body(model, fixture)
    }

    @discardableResult
    private func pay(_ f: CategoryFixture, _ amount: String, on date: Date, merchant: String = "Shop",
                     fileAs key: String? = nil) async throws -> ExpenseSnapshot {
        let expense = try await f.repository.capture(
            CapturedPaymentInput(amount: amount, merchant: merchant), at: date, defaultCurrency: .eur).expense
        if let key { try await f.repository.assign(categoryID: f.builtIn(key).id, to: expense.id, at: date) }
        return expense
    }

    @Test func thisMonthIsComparedWithLastMonthPerCurrency() async throws {
        try await withModel { model, f in
            try await pay(f, "30.00", on: Self.date(3, 2))
            try await pay(f, "20.00", on: Self.date(3, 14))
            try await pay(f, "35.00", on: Self.date(2, 20))
            try await pay(f, "$9.00", on: Self.date(3, 10))
            try await pay(f, "10.00", on: Self.date(1, 30))                // two months ago: ignored
            await model.reload()
            let summaries = Dictionary(uniqueKeysWithValues: model.summaries.map { ($0.currency.rawValue, $0) })
            #expect(model.summaries.map(\.currency.rawValue) == ["EUR", "USD"])
            #expect(summaries["EUR"]?.thisMonthText == "€50.00")
            #expect(summaries["EUR"]?.lastMonth == FigureText(label: "Last month", value: "€35.00"))
            #expect(summaries["EUR"]?.change == ChangeText(direction: .more, text: "€15.00 more than last month"))
            #expect(summaries["USD"]?.thisMonthText == "$9.00")
            #expect(summaries["USD"]?.change.text == "$9.00 more than last month")
        }
    }

    @Test func aFallAndNoChangeAreWordedAsSuchAndALastMonthOnlyCurrencyStillShows() async throws {
        try await withModel { model, f in
            try await pay(f, "10.00", on: Self.date(3, 3))
            try await pay(f, "25.00", on: Self.date(2, 3))
            try await pay(f, "$7.00", on: Self.date(2, 5))
            await model.reload()
            let byCurrency = Dictionary(uniqueKeysWithValues: model.summaries.map { ($0.currency.rawValue, $0) })
            #expect(byCurrency["EUR"]?.change == ChangeText(direction: .less, text: "€15.00 less than last month"))
            #expect(byCurrency["USD"]?.thisMonthText == "$0.00")
            #expect(byCurrency["USD"]?.change.text == "$7.00 less than last month")
            try await pay(f, "15.00", on: Self.date(3, 4))
            await model.reload()
            #expect(model.summaries.first { $0.currency == .eur }?.change == ChangeText(direction: .same, text: "Same as last month"))
        }
    }

    @Test func theTopThreeCategoriesOfThisMonthAreRankedByTotal() async throws {
        try await withModel { model, f in
            try await pay(f, "10.00", on: Self.date(3, 1), fileAs: "food")
            try await pay(f, "40.00", on: Self.date(3, 2), fileAs: "groceries")
            try await pay(f, "20.00", on: Self.date(3, 3), fileAs: "transport")
            try await pay(f, "5.00", on: Self.date(3, 4), fileAs: "coffee")
            try await pay(f, "99.00", on: Self.date(2, 4), fileAs: "coffee")        // last month does not count
            await model.reload()
            let rows = try #require(model.summaries.first).categoryRows
            #expect(rows.map(\.id) == ["groceries", "transport", "food"])
            #expect(rows.map(\.amountText) == ["€40.00", "€20.00", "€10.00"])
        }
    }

    @Test func theFiveNewestPaymentsAreListedNewestFirstWhateverTheirMonth() async throws {
        try await withModel { model, f in
            var stored: [(id: UUID, date: Date)] = []
            for (index, month) in [1, 2, 3, 3, 3, 3, 2].enumerated() {
                let when = Self.date(month, 5 + index)
                stored.append((try await pay(f, "\(index + 1).00", on: when).id, when))
            }
            await model.reload()
            let newest = stored.sorted { $0.date > $1.date }.prefix(HomeModel.recentLimit).map { $0.id }
            #expect(model.recent.map(\.id) == Array(newest))
            #expect(model.recent.count == 5)
        }
    }

    @Test func anEmptyStoreHasNoSummariesAndIsMarkedLoaded() async throws {
        try await withModel { model, _ in
            await model.reload()
            #expect(model.hasLoaded && model.summaries.isEmpty && model.recent.isEmpty)
        }
    }

    @Test func homeFollowsTheStoreWhileItObserves() async throws {
        let fixture = try await CategoryFixture.make()
        defer { fixture.destroy() }
        let model = HomeModel(
            store: fixture.repository, calendar: Self.calendar, locale: Locale(identifier: "en_US"), now: { Self.now })
        try await observing({ await model.observe() }, during: {
            #expect(await eventually { model.hasLoaded })
            let payment = try await pay(fixture, "12.00", on: Self.date(3, 9))
            #expect(await eventually { model.recent.map(\.id) == [payment.id] })
            #expect(model.summaries.first?.thisMonthText == "€12.00")
        })
    }

    @Test func theRepositoryReturnsTheNewestPaymentsLimitedByTheDatabase() async throws {
        let fixture = try await CategoryFixture.make()
        defer { fixture.destroy() }
        for day in 1...6 { try await pay(fixture, "\(day).00", on: Self.date(3, day)) }
        let newest = try await fixture.repository.recent(limit: 3)
        #expect(newest.map(\.paymentDate) == [Self.date(3, 6), Self.date(3, 5), Self.date(3, 4)])
        let none = try await fixture.repository.recent(limit: 0)
        #expect(none.isEmpty)
        let all = try await fixture.repository.recent(limit: 50)
        #expect(all.count == 6)
    }

    @Test func everyCatalogKeyResolvesToRealText() {
        for key in HomeText.catalogKeys {
            let value = Bundle.main.localizedString(forKey: key, value: "MISSING", table: nil)
            #expect(value != "MISSING" && value != key, "\(key)")
        }
    }
}
