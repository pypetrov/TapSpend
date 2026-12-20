import ExpenseCore
import Foundation
import Testing
@testable import TapSpend
/// Requirements 12.7 and 14.13: the Overview starts on This month, all cards and all categories, follows
/// the real store through every kind of change without `dataDidChange`, moves its period on at a day, month
/// or year change, and never lets an older load overwrite a newer one.
@MainActor
@Suite("Overview live updates")
struct OverviewLiveUpdateTests {
    private static let sofia: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Sofia")!
        calendar.locale = Locale(identifier: "en_US")
        return calendar
    }()
    private static func local(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
        sofia.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }
    private struct NoOptions: FilterOptionsStoring {
        func categories() async throws -> [CategorySnapshot] { [] }
        func cards() async throws -> [CardSnapshot] { [] }
        func changes() -> AsyncStream<Void> { AsyncStream { $0.finish() } }
    }
    @MainActor
    private final class Clock {
        var now: Date
        init(_ now: Date) { self.now = now }
    }
    // MARK: - Launch defaults (14.13)
    @Test func everyColdLaunchStartsOnThisMonthWithAllCardsAndCategories() async throws {
        let rig = try await CaptureRig.make(foreground: .unavailable)
        defer { rig.destroy() }
        let now = Self.local(2026, 3, 18, 10)
        let expected = try InsightsQuery.launchDefault(now: now, calendar: Self.sofia)
        let first = OverviewFilterModel(store: CatalogFilterOptions(dependencies: rig.dependencies), calendar: Self.sofia, now: { now })
        first.select(.lastMonth)
        first.selectCard(UUID())
        first.selectCategory(UUID())
        #expect(first.query != expected)
        try await rig.relaunch()
        // A cold launch builds a new Overview over the reopened store; no filter is carried over.
        let relaunched = OverviewFilterModel(store: CatalogFilterOptions(dependencies: rig.dependencies), calendar: Self.sofia, now: { now })
        #expect(relaunched.query == expected && relaunched.period == .thisMonth)
    }
    // MARK: - Every mutation recomputes through the store (12.7)
    @Test func captureAssignEditDeleteAndRestoreRecomputeWithoutDataDidChange() async throws {
        let rig = try await CaptureRig.make(foreground: .unavailable)
        defer { rig.destroy() }
        let query = try InsightsQuery.launchDefault(now: Date(), calendar: .current)
        let model = InsightsModel(
            store: LiveInsightsStore(dependencies: rig.dependencies), calendar: .current, locale: Locale(identifier: "en_US"))
        let tokenBefore = rig.session.refreshToken
        try await observing({ await model.observe(query: query) }, during: {
            #expect(await eventually { model.hasLoaded && model.isEmpty })
            // Capture through the real intent, as when a payment arrives while the app is open.
            let payment = try await rig.log(amount: "12.50").expense
            #expect(await eventually { model.sections.first?.categoryRows.map(\.id) == ["uncategorized"] })
            try await rig.repository.assign(categoryID: rig.someCategoryID, to: payment.id, at: Date())
            #expect(await eventually { model.sections.first?.categoryRows.map(\.id) == ["food"] })
            let currency = try #require(payment.money).currency
            let edit = ExpenseDraft(
                id: payment.id, money: Money(amount: 20, currency: currency), merchant: "Lidl",
                categoryID: rig.someCategoryID, paymentDate: payment.paymentDate)
            _ = try await rig.repository.update(edit, at: Date())
            #expect(await eventually { model.snapshot?.currencies.first?.total == 20 })
            try await rig.repository.delete(id: payment.id)
            #expect(await eventually { model.isEmpty })
            // Discard and Undo: the payment leaves the totals and comes back with the restore.
            let second = try await rig.log(amount: "7.00").expense
            #expect(await eventually { model.snapshot?.currencies.first?.total == 7 })
            let discarded = try await rig.repository.discard(id: second.id)
            #expect(await eventually { model.isEmpty })
            try await rig.repository.restore(discarded)
            #expect(await eventually { model.snapshot?.currencies.first?.total == 7 })
        })
        #expect(rig.session.refreshToken == tokenBefore)
    }
    // MARK: - Period rollover
    @Test(arguments: [ExpensePeriod.today, .thisMonth, .thisYear])
    func theSelectedPeriodMovesOnAcrossMidnightAMonthAndAYear(period: ExpensePeriod) async throws {
        let clock = Clock(Self.local(2025, 12, 31, 23, 59))
        let model = OverviewFilterModel(store: NoOptions(), calendar: Self.sofia, now: { clock.now })
        model.select(PeriodChoice(period))
        let before = model.query.interval
        let center = NotificationCenter()
        let name = Notification.Name("OverviewLiveUpdateTests.timeChanged")
        let ticks = notificationSignals(named: name, in: center)
        try await observing({ await model.followClock(ticks) }, during: {
            clock.now = Self.local(2026, 1, 1, 0, 1)
            center.post(name: name, object: nil)
            #expect(await eventually { model.query.interval != before })
        })
        let expected = try PeriodResolver().interval(for: period, now: clock.now, calendar: Self.sofia)
        #expect(model.query.interval == expected && model.period == period)
    }
    @Test func aCustomRangeAndTheCardAndCategoryAreKeptOnRollover() async throws {
        let clock = Clock(Self.local(2026, 1, 31, 23, 59))
        let model = OverviewFilterModel(store: NoOptions(), calendar: Self.sofia, now: { clock.now })
        model.beginCustomRange()
        model.draftStart = Self.local(2026, 1, 5)
        model.draftEnd = Self.local(2026, 1, 9)
        model.applyCustomRange()
        model.selectCard(UUID())
        model.selectCategory(UUID())
        let chosen = model.query
        let center = NotificationCenter()
        let name = Notification.Name("OverviewLiveUpdateTests.customRange")
        let ticks = notificationSignals(named: name, in: center)
        try await observing({ await model.followClock(ticks) }, during: {
            clock.now = Self.local(2026, 2, 1, 0, 1)
            center.post(name: name, object: nil)
            // Gives the signal time to be handled; there is no change to wait for.
            try await Task.sleep(for: .milliseconds(100))
        })
        #expect(model.query == chosen && model.period == .custom(start: Self.local(2026, 1, 5), end: Self.local(2026, 1, 9)))
    }
    // MARK: - No stale result (a changed query during a load)
    private actor Gate {
        private var isOpen = false
        private var waiters: [CheckedContinuation<Void, Never>] = []
        var blockedCount: Int { waiters.count }
        func wait() async {
            guard !isOpen else { return }
            await withCheckedContinuation { waiters.append($0) }
        }
        func open() {
            isOpen = true
            waiters.forEach { $0.resume() }
            waiters = []
        }
    }
    /// The real repository, except that reading `slow` waits at the gate and ignores cancellation.
    private struct GatedStore: InsightsStoring {
        let base: CoreDataRepository
        let slow: DateInterval
        let gate: Gate
        func query(_ query: ExpenseQuery) async throws -> [ExpenseSnapshot] {
            if query.interval == slow { await gate.wait() }
            return try await base.query(query)
        }
        func categories() async throws -> [CategorySnapshot] { try await base.categories() }
        func cards() async throws -> [CardSnapshot] { try await base.cards() }
        func changes() -> AsyncStream<Void> { base.changes() }
    }
    @Test func aSlowOlderLoadNeverOverwritesTheNewerQuery() async throws {
        let fixture = try await CategoryFixture.make()
        defer { fixture.destroy() }
        let food = fixture.builtIn("food").id
        let january = Self.interval(2026, 1)
        let february = Self.interval(2026, 2)
        for (amount, day) in [(10, Self.local(2026, 1, 10)), (5, Self.local(2026, 2, 10))] {
            let draft = ExpenseDraft(money: Money(amount: Decimal(amount), currency: .eur), categoryID: food, paymentDate: day)
            _ = try await fixture.repository.saveManual(draft, at: day)
        }
        let gate = Gate()
        let model = InsightsModel(
            store: GatedStore(base: fixture.repository, slow: january, gate: gate), calendar: Self.sofia,
            locale: Locale(identifier: "en_US"))
        let older = Task { await model.observe(query: InsightsQuery(interval: january)) }
        while await gate.blockedCount == 0 { try await Task.sleep(for: .milliseconds(10)) }
        // The view cancels the old task and starts the new one while the old read is still in flight.
        older.cancel()
        try await observing({ await model.observe(query: InsightsQuery(interval: february)) }, during: {
            #expect(await eventually { model.snapshot?.currencies.first?.total == 5 })
            await gate.open()
            await older.value
            #expect(model.snapshot?.currencies.first?.total == 5)
        })
    }
    private static func interval(_ year: Int, _ month: Int) -> DateInterval {
        DateInterval(start: local(year, month, 1), end: local(year, month + 1, 1))
    }
}
