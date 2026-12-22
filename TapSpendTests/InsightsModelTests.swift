import ExpenseCore
import Foundation
import Testing
@testable import TapSpend

/// Requirements 14.1 to 14.7 and 14.11 against a real store: the model loads the period's expenses,
/// the aggregator sums them, and the sections list each currency apart, with an Uncategorized row for
/// pending payments that have an amount and an Unknown card row for expenses with no card.
@MainActor
@Suite("Insights model")
struct InsightsModelTests {
    private static let day = Date(timeIntervalSince1970: 1_800_000_000)
    private static let month = DateInterval(
        start: Date(timeIntervalSince1970: 1_798_761_600), end: Date(timeIntervalSince1970: 1_801_440_000))
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()
    private let groceries = CategoryCatalog.category(forKey: "groceries")!
    private let food = CategoryCatalog.category(forKey: "food")!

    private func decimal(_ text: String) -> Decimal { Decimal(string: text, locale: Locale(identifier: "en_US_POSIX"))! }

    private func withRig(_ body: (InsightsModel, CategoryFixture) async throws -> Void) async throws {
        let fixture = try await CategoryFixture.make()
        defer { fixture.destroy() }
        let model = InsightsModel(store: fixture.repository, calendar: Self.calendar, locale: Locale(identifier: "en_US"))
        try await body(model, fixture)
    }

    @discardableResult
    private func file(
        _ amount: String, _ currency: CurrencyCode = .eur, category: UUID, card: UUID? = nil, at date: Date = Self.day,
        in fixture: CategoryFixture
    ) async throws -> ExpenseSnapshot {
        let draft = ExpenseDraft(
            money: Money(amount: decimal(amount), currency: currency), cardID: card, categoryID: category, paymentDate: date)
        return try await fixture.repository.saveManual(draft, at: date)
    }

    @discardableResult
    private func capturePending(_ amount: String?, card: String? = nil, in fixture: CategoryFixture) async throws -> ExpenseSnapshot {
        try await fixture.repository.capture(
            CapturedPaymentInput(amount: amount, merchant: "Insights pending", cardName: card), at: Self.day, defaultCurrency: .eur
        ).expense
    }

    // MARK: - Mapping

    @Test func rowsMapTheSnapshotWithExactTotals() async throws {
        try await withRig { model, fixture in
            try await file("10.05", category: groceries.id, in: fixture)
            try await file("20.05", category: groceries.id, in: fixture)
            try await file("0.20", category: food.id, in: fixture)
            await model.reload(query: InsightsQuery(interval: Self.month))
            let section = try #require(model.sections.first)
            #expect(model.sections.count == 1 && section.id == "EUR")
            #expect(section.totalText == "€30.30" && section.countText == "3 expenses")
            #expect(section.categoryRows.map(\.title) == ["Groceries", "Food"])
            #expect(section.categoryRows.map(\.amountText) == ["€30.10", "€0.20"])
            #expect(section.categoryRows.map(\.shareText) == ["99.3%", "0.7%"])
            #expect(section.categoryRows.map(\.countText) == ["2 expenses", "1 expense"])
            #expect(section.categoryRows.map(\.identifier) == ["insights.category.groceries", "insights.category.food"])
            // The snapshot behind the rows is kept whole for the charts and the history.
            #expect(model.snapshot?.currencies.first?.total == decimal("30.30"))
        }
    }

    @Test func eachCurrencyGetsItsOwnSectionAndNothingIsConverted() async throws {
        try await withRig { model, fixture in
            try await file("10.00", .eur, category: groceries.id, in: fixture)
            try await file("5.00", .usd, category: food.id, in: fixture)
            await model.reload(query: InsightsQuery(interval: Self.month))
            #expect(model.sections.map(\.id) == ["EUR", "USD"])
            #expect(model.sections.map(\.totalText) == ["€10.00", "$5.00"])
            #expect(model.sections[0].categoryRows.map(\.title) == ["Groceries"])
            #expect(model.sections[1].categoryRows.map(\.title) == ["Food"])
            #expect(model.sections.map(\.countText) == ["1 expense", "1 expense"])
        }
    }

    @Test func pendingPaymentsWithAnAmountAreUncategorizedAndCardlessOnesAreUnknownCard() async throws {
        try await withRig { model, fixture in
            let card = try await fixture.repository.seedCard(walletName: "Insights test wallet", displayName: nil, colorToken: "blue", at: Self.day)
            try await file("20.00", category: groceries.id, card: card.id, in: fixture)
            try await capturePending("7.50", in: fixture)
            await model.reload(query: InsightsQuery(interval: Self.month))
            let section = try #require(model.sections.first)
            #expect(section.totalText == "€27.50")
            #expect(section.categoryRows.map(\.identifier) == ["insights.category.groceries", "insights.category.uncategorized"])
            #expect(section.categoryRows.last?.title == "Uncategorized" && section.categoryRows.last?.amountText == "€7.50")
            #expect(section.cardRows.map(\.title) == ["Insights test wallet", "Unknown card"])
            #expect(section.cardRows.map(\.identifier) == ["insights.card.\(card.id.uuidString)", "insights.card.unknown"])
        }
    }

    @Test func pendingPaymentsWithoutAnAmountCountForNothing() async throws {
        try await withRig { model, fixture in
            try await capturePending(nil, in: fixture)
            await model.reload(query: InsightsQuery(interval: Self.month))
            #expect(model.hasLoaded && model.sections.isEmpty)
            #expect(model.snapshot?.matchingExpenseCount == 1 && !model.isEmpty)
            try await file("4.00", category: food.id, in: fixture)
            await model.reload(query: InsightsQuery(interval: Self.month))
            #expect(model.sections.first?.totalText == "€4.00" && model.sections.first?.countText == "1 expense")
            #expect(model.sections.first?.categoryRows.map(\.identifier) == ["insights.category.food"])
        }
    }

    @Test func nothingMatchingGivesNoSectionsAndIsEmpty() async throws {
        try await withRig { model, _ in
            #expect(!model.hasLoaded && !model.isEmpty)
            await model.reload(query: InsightsQuery(interval: Self.month))
            #expect(model.sections.isEmpty && model.isEmpty)
        }
    }

    // MARK: - Ordering

    @Test func rowsAreDescendingAndEqualTotalsFollowTheAggregatorsStableOrder() async throws {
        try await withRig { model, fixture in
            let first = try await fixture.repository.addCategory(name: "Insights tie one", symbolName: "tag", colorToken: "pink", at: Self.day)
            let second = try await fixture.repository.addCategory(name: "Insights tie two", symbolName: "tag", colorToken: "teal", at: Self.day)
            // Stored in the opposite order to the expected one, so the order cannot come from storage.
            try await file("5.00", category: second.id, in: fixture)
            try await file("5.00", category: first.id, in: fixture)
            try await file("9.00", category: food.id, in: fixture)
            try await file("1.00", category: groceries.id, in: fixture)
            await model.reload(query: InsightsQuery(interval: Self.month))
            let tied = [first, second].sorted { $0.id.uuidString < $1.id.uuidString }.map(\.name)
            let titles = try #require(model.sections.first).categoryRows.map(\.title)
            #expect(titles == ["Food"] + tied + ["Groceries"])
        }
    }

    @Test func cardRowsAreDescendingWithUnknownCardLastWhenTied() async throws {
        try await withRig { model, fixture in
            let card = try await fixture.repository.seedCard(walletName: "Insights order wallet", displayName: nil, colorToken: "blue", at: Self.day)
            try await file("5.00", category: food.id, in: fixture)
            try await file("5.00", category: food.id, card: card.id, in: fixture)
            try await file("8.00", category: food.id, in: fixture)
            await model.reload(query: InsightsQuery(interval: Self.month))
            let rows = try #require(model.sections.first).cardRows
            #expect(rows.map(\.amountText) == ["€13.00", "€5.00"])
            #expect(rows.map(\.id) == ["unknown", card.id.uuidString])
        }
    }

    // MARK: - Filters

    @Test func thePeriodCardAndCategoryChangeTheResult() async throws {
        try await withRig { model, fixture in
            let card = try await fixture.repository.seedCard(walletName: "Insights filter wallet", displayName: nil, colorToken: "blue", at: Self.day)
            try await file("10.00", category: groceries.id, card: card.id, in: fixture)
            try await file("20.00", category: food.id, in: fixture)
            let lastMonth = Self.day.addingTimeInterval(-40 * 86_400)
            try await file("40.00", category: food.id, at: lastMonth, in: fixture)
            let all = InsightsQuery(interval: Self.month)
            await model.reload(query: all)
            #expect(model.sections.first?.totalText == "€30.00")
            await model.reload(query: InsightsQuery(interval: Self.month, cardID: card.id))
            #expect(model.sections.first?.totalText == "€10.00")
            #expect(model.sections.first?.cardRows.count == 1)
            await model.reload(query: InsightsQuery(interval: Self.month, categoryID: food.id))
            #expect(model.sections.first?.totalText == "€20.00")
            #expect(model.sections.first?.categoryRows.map(\.title) == ["Food"])
            let earlier = DateInterval(start: lastMonth.addingTimeInterval(-86_400), end: lastMonth.addingTimeInterval(86_400))
            await model.reload(query: InsightsQuery(interval: earlier))
            #expect(model.sections.first?.totalText == "€40.00")
            await model.reload(query: InsightsQuery(interval: Self.month, cardID: card.id, categoryID: food.id))
            #expect(model.sections.isEmpty && model.isEmpty)
        }
    }

    @Test func theHistoryListsTheMatchingExpensesAndEmptiesWithTheFilters() async throws {
        try await withRig { model, fixture in
            let older = try await file("5.00", category: food.id, at: Self.day.addingTimeInterval(-86_400), in: fixture)
            let newer = try await file("10.00", category: groceries.id, in: fixture)
            await model.reload(query: InsightsQuery(interval: Self.month))
            #expect(model.days.flatMap(\.rows).map(\.id) == [newer.id, older.id])
            #expect(model.days.flatMap(\.rows).map(\.route) == [.editExpense(newer.id), .editExpense(older.id)])
            #expect(model.sections.first?.chart.points.count == 31)
            await model.reload(query: InsightsQuery(interval: Self.month, categoryID: food.id))
            #expect(model.days.flatMap(\.rows).map(\.id) == [older.id])
            await model.reload(query: InsightsQuery(interval: Self.month, cardID: UUID()))
            #expect(model.isEmpty && model.days.isEmpty && model.sections.isEmpty)
        }
    }
    // MARK: - Following the store

    @Test func theSectionsFollowAPaymentCapturedAndThenFiled() async throws {
        try await withRig { model, fixture in
            let query = InsightsQuery(interval: Self.month)
            try await observing({ await model.observe(query: query) }, during: {
                #expect(await eventually { model.hasLoaded })
                #expect(model.sections.isEmpty)
                let pending = try await capturePending("7.50", in: fixture)
                #expect(await eventually { model.sections.first?.categoryRows.map(\.id) == ["uncategorized"] })
                try await fixture.repository.assign(categoryID: food.id, to: pending.id, at: Self.day)
                #expect(await eventually { model.sections.first?.categoryRows.map(\.id) == ["food"] })
                #expect(model.sections.first?.totalText == "€7.50")
            })
        }
    }
}
