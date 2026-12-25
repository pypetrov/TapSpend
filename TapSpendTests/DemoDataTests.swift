import ExpenseCore
import Foundation
import Testing
@testable import TapSpend

#if DEBUG
/// Requirement 29.4: the long-history demo data is the same every time and big enough to scroll through.
@MainActor
@Suite("Demo data")
struct DemoDataTests {
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()
    /// 2027-12-24 12:00 UTC.
    private static let now = Date(timeIntervalSince1970: 1_829_649_600)

    @Test func theLongHistoryIsThousandFiledPaymentsFromNewYearToNowAndTheSameEveryTime() {
        let first = DemoData.longHistory(now: Self.now, calendar: Self.calendar)
        let second = DemoData.longHistory(now: Self.now, calendar: Self.calendar)
        #expect(first == second)
        let distinctIDs = Set(first.map { $0.id })
        #expect(first.count == 1_000 && distinctIDs.count == 1_000)
        let yearStart = Self.calendar.dateInterval(of: .year, for: Self.now)!.start
        let inRange = first.allSatisfy { $0.paymentDate >= yearStart && $0.paymentDate <= Self.now }
        #expect(inRange)
        #expect(first.first?.paymentDate == yearStart)
        let filed = first.allSatisfy { $0.categoryID != nil && $0.money != nil && $0.cardID == nil }
        #expect(filed)
        let days = Set(first.map { Self.calendar.startOfDay(for: $0.paymentDate) })
        #expect(days.count > 300, "Only \(days.count) day sections")
    }

    @Test func storingItGivesThisYearsActivityAThousandRowsInDayOrder() async throws {
        let fixture = try await CategoryFixture.make()
        defer { fixture.destroy() }
        try await fixture.repository.insertAll(DemoData.longHistory(now: Self.now, calendar: Self.calendar))
        let year = try PeriodResolver().interval(for: .thisYear, now: Self.now, calendar: Self.calendar)
        let model = ActivityModel(store: fixture.repository, calendar: Self.calendar, locale: Locale(identifier: "en_US"))
        await model.reload(query: InsightsQuery(interval: year))
        #expect(model.matchingCount == 1_000)
        let dayIDs = model.days.map(\.id)
        #expect(dayIDs == dayIDs.sorted(by: >))
        #expect(model.days.count > 300)
    }
}
#endif
