import Foundation
import PropertyBased
import Testing
@testable import ExpenseCore

/// Feature: apple-pay-expense-tracker, Property 29: Chart_Selection membership.
/// Validates: Requirements 33.5, 33.6, 33.7, 33.15.
@Suite("Property 29: chart selection membership")
struct ChartSelectionPropertyTests {
    @Test func aSelectionListsExactlyThePaymentsOfItsBarsAndTheirTotalsAddUpToTheBarHeights() async {
        await propertyCheck(
            count: 500,
            input: InsightsGen.expense.array(of: 0...25), Gen.int(in: 0...30), Gen.int(in: 1...120),
            Gen.int(in: 0...(CalendarFixtures.zones.count - 1)), Gen.int(in: 0...3), Gen.int(in: 0...4),
            Gen.int(in: 0...1_000), Gen.int(in: 0...1_000)
        ) { expenses, startDay, dayCount, zoneIndex, cardChoice, categoryChoice, firstPick, lastPick in
            let calendar = CalendarFixtures.calendar(CalendarFixtures.zones[zoneIndex])
            let firstDay = calendar.date(byAdding: .day, value: startDay - 3, to: InsightsGen.base)!
            let lastDay = calendar.date(byAdding: .day, value: dayCount - 1, to: firstDay)!
            let period = try PeriodResolver().interval(for: .custom(start: firstDay, end: lastDay), now: firstDay, calendar: calendar)
            let query = InsightsQuery(
                interval: period,
                cardID: cardChoice == 3 ? nil : InsightsGen.cards[cardChoice],
                categoryID: categoryChoice == 4 ? nil : InsightsGen.categories[categoryChoice]
            )
            let snapshot = InsightsAggregator().aggregate(expenses: expenses, query: query, calendar: calendar)
            let matching = InsightsReference(expenses: expenses, query: query).matching
            guard let anyChart = snapshot.currencies.first?.chart else { return }
            let granularity = snapshot.granularity
            let count = anyChart.count
            func interval(_ selection: ChartSelection) -> DateInterval {
                selection.interval(in: anyChart, period: period, granularity: granularity, calendar: calendar)
            }
            func members(_ selection: ChartSelection) -> [ExpenseSnapshot] {
                selection.members(matching, buckets: anyChart, period: period, granularity: granularity, calendar: calendar)
            }

            // The reference: each payment's bar, found from its own day or month and not from the interval.
            let starts = anyChart.map(\.start)
            func barIndex(_ expense: ExpenseSnapshot) -> Int? {
                let start = granularity == .day
                    ? calendar.startOfDay(for: expense.paymentDate)
                    : calendar.dateInterval(of: .month, for: expense.paymentDate)?.start
                return start.flatMap { starts.firstIndex(of: $0) }
            }

            // One range of bars, picked in either drag direction.
            let selection = ChartSelection(from: firstPick % count, to: lastPick % count)
            let range = selection.firstBucket...selection.lastBucket
            #expect(selection.firstBucket <= selection.lastBucket)
            let chosen = members(selection)
            #expect(chosen.map(\.id) == matching.filter { barIndex($0).map(range.contains) ?? false }.map(\.id))

            // The interval is half-open, ordered, and stays inside the period.
            let chosenInterval = interval(selection)
            #expect(chosenInterval.start >= period.start && chosenInterval.end <= period.end)
            #expect(chosenInterval.start == max(starts[range.lowerBound], period.start))

            // 33.15: each currency's member total is the sum of the selected bar heights.
            let totals = selection.totals(chosen)
            for insights in snapshot.currencies {
                let heights = insights.chart[range].reduce(Decimal(0)) { $0 + $1.total }
                #expect(totals[insights.currency] ?? 0 == heights, "\(insights.currency)")
            }
            #expect(Set(totals.keys).isSubset(of: Set(snapshot.currencies.map(\.currency))))

            // Selecting every bar lists every matching payment.
            let everything = ChartSelection(from: 0, to: count - 1)
            #expect(members(everything).map(\.id) == matching.map(\.id))
            #expect(interval(everything) == period)

            // The single bars partition the matching payments: each is in exactly one.
            var seen = Set<UUID>()
            for bucket in 0..<count {
                for expense in members(ChartSelection(bucket: bucket)) {
                    #expect(seen.insert(expense.id).inserted, "a payment is in two bars")
                }
            }
            #expect(seen == Set(matching.map(\.id)))
        }
    }

    @Test func theLastSecondOfABarIsInItAndTheNextMidnightIsInTheNextBar() {
        let calendar = CalendarFixtures.calendar("UTC")
        let start = calendar.startOfDay(for: InsightsGen.base)
        let buckets = (0..<3).map { ChartBucket(start: calendar.date(byAdding: .day, value: $0, to: start)!, total: 0) }
        let period = DateInterval(start: start, end: calendar.date(byAdding: .day, value: 3, to: start)!)
        func expense(at date: Date) -> ExpenseSnapshot {
            ExpenseSnapshot(id: UUID(), money: Money(amount: 1, currency: .eur), paymentDate: date, cardID: nil, categoryID: nil)
        }
        let lastSecond = expense(at: buckets[1].start.addingTimeInterval(-1))
        let midnight = expense(at: buckets[1].start)
        let all = [lastSecond, midnight]
        let first = ChartSelection(bucket: 0).members(all, buckets: buckets, period: period, granularity: .day, calendar: calendar)
        let second = ChartSelection(bucket: 1).members(all, buckets: buckets, period: period, granularity: .day, calendar: calendar)
        #expect(first.map(\.id) == [lastSecond.id])
        #expect(second.map(\.id) == [midnight.id])
    }

    @Test func aTapSelectsABarASecondTapExtendsToARangeAndATapOnASelectedBarClears() {
        #expect(ChartSelection.afterTap(on: 4, current: nil) == ChartSelection(bucket: 4))
        #expect(ChartSelection.afterTap(on: 4, current: ChartSelection(bucket: 4)) == nil)
        #expect(ChartSelection.afterTap(on: 9, current: ChartSelection(bucket: 4)) == ChartSelection(from: 4, to: 9))
        #expect(ChartSelection.afterTap(on: 1, current: ChartSelection(bucket: 4)) == ChartSelection(from: 1, to: 4))
        // A range: inside clears, at either end too; outside starts over with one bar.
        let range = ChartSelection(from: 2, to: 6)
        for inside in 2...6 { #expect(ChartSelection.afterTap(on: inside, current: range) == nil) }
        #expect(ChartSelection.afterTap(on: 7, current: range) == ChartSelection(bucket: 7))
        #expect(ChartSelection.afterTap(on: 0, current: range) == ChartSelection(bucket: 0))
    }

    @Test func aSelectionPastTheLastBarIsClampedAndOrderedWhateverTheDragDirection() {
        let calendar = CalendarFixtures.calendar("UTC")
        let start = calendar.startOfDay(for: InsightsGen.base)
        let buckets = (0..<3).map { ChartBucket(start: calendar.date(byAdding: .day, value: $0, to: start)!, total: 0) }
        let period = DateInterval(start: start, end: calendar.date(byAdding: .day, value: 3, to: start)!)
        #expect(ChartSelection(from: 2, to: 0) == ChartSelection(from: 0, to: 2))
        #expect(ChartSelection(from: -4, to: 1).firstBucket == 0)
        let clamped = ChartSelection(from: 1, to: 9).interval(in: buckets, period: period, granularity: .day, calendar: calendar)
        #expect(clamped == DateInterval(start: buckets[1].start, end: period.end))
        #expect(ChartSelection(bucket: 0).interval(in: [], period: period, granularity: .day, calendar: calendar).duration == 0)
        #expect(ChartSelection(bucket: 1).isSingleBucket && !ChartSelection(from: 0, to: 1).isSingleBucket)
    }
}
