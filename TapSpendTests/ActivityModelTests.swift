import ExpenseCore
import Foundation
import Testing
@testable import TapSpend

/// A store that reads from the real repository but cannot save, to show a refused action changes nothing.
private struct ReadOnlyActivityStore: ActivityStoring {
    let base: CoreDataRepository
    func query(_ query: ExpenseQuery) async throws -> [ExpenseSnapshot] { try await base.query(query) }
    func categories() async throws -> [CategorySnapshot] { try await base.categories() }
    func cards() async throws -> [CardSnapshot] { try await base.cards() }
    func changes() -> AsyncStream<Void> { base.changes() }
    func assign(categoryID: UUID, to expenseID: UUID, at date: Date) async throws { throw TestFailure() }
    func deleteExpense(id: UUID) async throws { throw TestFailure() }
}

/// Requirements 27.8 to 27.11 and 29.1 to 29.3 through the Activity list's model, on a real store.
@MainActor
@Suite("Activity model")
struct ActivityModelTests {
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()
    /// 2027-01-15 12:00 UTC, so the days around it are easy to place.
    private static let noon = Date(timeIntervalSince1970: TimeInterval(1_800_000_000 - 1_800_000_000 % 86_400 + 12 * 3_600))
    private static var period: InsightsQuery {
        InsightsQuery(interval: DateInterval(start: noon.addingTimeInterval(-5 * 86_400), end: noon.addingTimeInterval(5 * 86_400)))
    }

    private func withModel(
        _ body: (ActivityModel, CategoryFixture) async throws -> Void
    ) async throws {
        let fixture = try await CategoryFixture.make()
        defer { fixture.destroy() }
        let model = ActivityModel(store: fixture.repository, calendar: Self.calendar, locale: Locale(identifier: "en_US"))
        try await observing({ await model.observe(query: Self.period) }, during: { try await body(model, fixture) })
    }

    @discardableResult
    private func pay(_ fixture: CategoryFixture, _ merchant: String?, daysAgo: Double = 0, card: String? = nil,
                     fileAs key: String? = nil) async throws -> ExpenseSnapshot {
        let date = Self.noon.addingTimeInterval(-daysAgo * 86_400)
        let expense = try await fixture.repository.capture(
            CapturedPaymentInput(amount: "5.00", merchant: merchant, cardName: card), at: date, defaultCurrency: .eur).expense
        if let key {
            try await fixture.repository.assign(categoryID: fixture.builtIn(key).id, to: expense.id, at: date)
        }
        return expense
    }

    @Test func paymentsAreGroupedByDayNewestFirstWithOneRowPerPayment() async throws {
        try await withModel { model, f in
            let today = try await pay(f, "Lidl")
            let todayEarlier = try await pay(f, "Billa", daysAgo: 0.1)
            let yesterday = try await pay(f, "Shell", daysAgo: 1)
            let older = try await pay(f, "Kaufland", daysAgo: 3)
            #expect(await eventually { model.matchingCount == 4 })
            #expect(model.days.count == 3)
            #expect(model.days.map { $0.rows.map(\.id) } == [[today.id, todayEarlier.id], [yesterday.id], [older.id]])
            #expect(model.days.map(\.id) == model.days.map(\.id).sorted(by: >))
            #expect(model.periodCount == 4)
        }
    }

    @Test func searchKeepsTheMatchingMerchantsInOrderAndIgnoresCaseDiacriticsAndSpacing() async throws {
        try await withModel { model, f in
            let first = try await pay(f, "Café Niño", daysAgo: 0)
            _ = try await pay(f, "Billa", daysAgo: 1)
            let last = try await pay(f, "  CAFE   nino  ", daysAgo: 2)
            #expect(await eventually { model.matchingCount == 3 })
            model.updateSearch("cafe NIÑO")
            #expect(model.days.flatMap(\.rows).map(\.id) == [first.id, last.id])
            #expect(model.periodCount == 3)
            model.updateSearch("zzz")
            #expect(model.days.isEmpty && model.periodCount == 3 && model.isSearching)
            model.updateSearch("   ")
            #expect(model.matchingCount == 3 && !model.isSearching)
        }
    }

    @Test func selectingBarsNarrowsTheListAndTheSearchAppliesWithinTheSelection() async throws {
        try await withModel { model, f in
            let today = try await pay(f, "Lidl")
            let yesterday = try await pay(f, "Billa", daysAgo: 1)
            let older = try await pay(f, "Lidl", daysAgo: 3)
            #expect(await eventually { model.matchingCount == 3 && model.chart != nil })
            #expect(model.chart?.points.count == 11 && model.chartSelection == nil && model.selectionChip == nil)
            // The period spans eleven days, from five days before noon; today's bar is the sixth.
            model.select(ChartSelection(bucket: 5))
            #expect(model.days.flatMap(\.rows).map(\.id) == [today.id])
            let chip = try #require(model.selectionChip).text
            #expect(chip.contains("1 expense") && chip.contains("€5.00"), "\(chip)")
            model.select(ChartSelection(from: 4, to: 5))
            #expect(model.days.flatMap(\.rows).map(\.id) == [today.id, yesterday.id])
            #expect(try #require(model.selectionChip).text.contains("2 expenses"))
            model.updateSearch("lidl")
            #expect(model.days.flatMap(\.rows).map(\.id) == [today.id])
            model.select(nil)
            #expect(model.days.flatMap(\.rows).map(\.id) == [today.id, older.id])
            model.updateSearch("")
            #expect(model.chartSelection == nil && model.selectionChip == nil && model.matchingCount == 3)
            // A bar with no payments lists nothing, and the selection stays so it can be cleared.
            model.select(ChartSelection(bucket: 0))
            #expect(model.days.isEmpty && model.chartSelection != nil && model.periodCount == 3)
        }
    }
    @Test func aNewFilterQueryClearsTheSelectionButAStoreChangeDoesNot() async throws {
        try await withModel { model, f in
            _ = try await pay(f, "Lidl")
            #expect(await eventually { model.chart != nil })
            model.select(ChartSelection(bucket: 5))
            _ = try await pay(f, "Billa", daysAgo: 0.1)
            #expect(await eventually { model.matchingCount == 2 })
            #expect(model.chartSelection == ChartSelection(bucket: 5))
            // A period one day shorter still holds both payments, so only the filter change can end the selection.
            var shorter = Self.period
            shorter.interval = DateInterval(start: shorter.interval.start.addingTimeInterval(86_400), end: shorter.interval.end)
            await model.reload(query: shorter)
            #expect(model.matchingCount == 2)
            #expect(model.chartSelection == nil && model.selectionChip == nil)
        }
    }
    @Test func aPaymentWithoutAMerchantMatchesOnlyAnEmptySearch() async throws {
        try await withModel { model, f in
            _ = try await pay(f, nil)
            #expect(await eventually { model.matchingCount == 1 })
            model.updateSearch("a")
            #expect(model.matchingCount == 0)
        }
    }

    @Test func theFiltersNarrowTheListToTheSelectedCardAndCategory() async throws {
        let fixture = try await CategoryFixture.make()
        defer { fixture.destroy() }
        let ubb = try await pay(fixture, "A", card: "UBB", fileAs: "food")
        _ = try await pay(fixture, "B", card: "Revolut", fileAs: "food")
        _ = try await pay(fixture, "C", card: "UBB", fileAs: "groceries")
        var query = Self.period
        query.cardID = ubb.cardID
        query.categoryID = fixture.builtIn("food").id
        let model = ActivityModel(store: fixture.repository, calendar: Self.calendar, locale: Locale(identifier: "en_US"))
        await model.reload(query: query)
        #expect(model.days.flatMap(\.rows).map(\.id) == [ubb.id])
    }

    @Test func changingTheCategoryFilesThePaymentAndTheListFollows() async throws {
        try await withModel { model, f in
            let payment = try await pay(f, "Lidl")
            #expect(await eventually { model.matchingCount == 1 })
            #expect(model.days.first?.rows.first?.categoryTitle == "Uncategorized")
            let food = f.builtIn("food")
            let changed = await model.changeCategory(of: payment.id, to: food.id)
            #expect(changed)
            #expect(await eventually { model.days.first?.rows.first?.categoryTitle == food.name })
            let stored = try #require(try await f.repository.expense(id: payment.id))
            #expect(stored.categoryID == food.id && model.actionFailed == false)
        }
    }

    @Test func deletingAPaymentRemovesItsRowOnly() async throws {
        try await withModel { model, f in
            let doomed = try await pay(f, "Gone")
            let kept = try await pay(f, "Kept", daysAgo: 1)
            #expect(await eventually { model.matchingCount == 2 })
            let deleted = await model.delete(doomed.id)
            #expect(deleted)
            #expect(await eventually { model.days.flatMap(\.rows).map(\.id) == [kept.id] })
        }
    }

    @Test func aRefusedSaveChangesNothingAndIsReported() async throws {
        let fixture = try await CategoryFixture.make()
        defer { fixture.destroy() }
        let payment = try await pay(fixture, "Lidl")
        let model = ActivityModel(
            store: ReadOnlyActivityStore(base: fixture.repository), calendar: Self.calendar, locale: Locale(identifier: "en_US"))
        await model.reload(query: Self.period)
        let changed = await model.changeCategory(of: payment.id, to: fixture.builtIn("food").id)
        #expect(!changed && model.actionFailed)
        model.dismissFailure()
        #expect(!model.actionFailed)
        let deleted = await model.delete(payment.id)
        #expect(!deleted && model.actionFailed)
        let stored = try #require(try await fixture.repository.expense(id: payment.id))
        #expect(stored.categoryID == nil)
    }

    @Test func aPaymentCapturedWhileTheListIsOpenAppearsWithoutReloading() async throws {
        try await withModel { model, f in
            #expect(await eventually { model.hasLoaded })
            #expect(model.periodCount == 0)
            let payment = try await pay(f, "Live")
            #expect(await eventually { model.days.flatMap(\.rows).map(\.id) == [payment.id] })
        }
    }

    @Test func onlyActiveCategoriesCanBeChosen() async throws {
        try await withModel { model, f in
            #expect(await eventually { model.hasLoaded })
            let coffee = f.builtIn("coffee")
            try await f.repository.archiveCategory(id: coffee.id)
            _ = try await pay(f, "Trigger a reload")
            #expect(await eventually { !model.activeCategories.contains { $0.id == coffee.id } && !model.activeCategories.isEmpty })
            let allActive = model.activeCategories.allSatisfy { $0.isActive }
            #expect(allActive)
        }
    }
}
