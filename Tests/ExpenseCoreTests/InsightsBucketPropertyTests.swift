import Foundation
import PropertyBased
import Testing
@testable import ExpenseCore

/// Feature: apple-pay-expense-tracker, Property 14: Insight bucket partition and ordering.
/// Validates: Requirements 14.8, 14.9.
@Suite("Property 14: insight bucket partition and ordering")
struct InsightsBucketPropertyTests {
    @Test func chartsPartitionEveryAmountIntoExactlyOneBucketAndDayGroupsAreNewestFirst() async {
        // A whole-day custom period of 1...120 days, so "up to 31 days" is unambiguous.
        await propertyCheck(
            count: 500,
            input: InsightsGen.expense.array(of: 0...25), Gen.int(in: 0...30), Gen.int(in: 1...120),
            Gen.int(in: 0...(CalendarFixtures.zones.count - 1)), Gen.int(in: 0...3), Gen.int(in: 0...4)
        ) { expenses, startDay, dayCount, zoneIndex, cardChoice, categoryChoice in
            let calendar = CalendarFixtures.calendar(CalendarFixtures.zones[zoneIndex])
            let firstDay = calendar.date(byAdding: .day, value: startDay - 3, to: InsightsGen.base)!
            let lastDay = calendar.date(byAdding: .day, value: dayCount - 1, to: firstDay)!
            let interval = try PeriodResolver().interval(for: .custom(start: firstDay, end: lastDay), now: firstDay, calendar: calendar)
            let query = InsightsQuery(
                interval: interval,
                cardID: cardChoice == 3 ? nil : InsightsGen.cards[cardChoice],
                categoryID: categoryChoice == 4 ? nil : InsightsGen.categories[categoryChoice]
            )

            let snapshot = InsightsAggregator().aggregate(expenses: expenses, query: query, calendar: calendar)
            let reference = InsightsReference(expenses: expenses, query: query)

            // Daily buckets for up to 31 days, monthly for longer (14.8).
            let expectedGranularity: ChartGranularity = dayCount <= 31 ? .day : .month
            #expect(snapshot.granularity == expectedGranularity, "\(dayCount) days")

            for insights in snapshot.currencies {
                let chart = insights.chart
                #expect(!chart.isEmpty)

                // Buckets are strictly increasing, start inside the period's first unit, and are unique.
                #expect(zip(chart, chart.dropFirst()).allSatisfy { $0.start < $1.start })
                #expect(chart.allSatisfy { $0.start < interval.end })

                if expectedGranularity == .day {
                    #expect(chart.count == dayCount)
                    #expect(chart.allSatisfy { calendar.startOfDay(for: $0.start) == $0.start })
                } else {
                    #expect(chart.allSatisfy { calendar.component(.day, from: $0.start) == 1 })
                }

                // Conservation: bucket totals add up to the currency total, so every included amount landed in some bucket.
                #expect(chart.reduce(Decimal(0)) { $0 + $1.total } == insights.total)

                // Exactly one bucket per amount: recompute each bucket's total independently.
                var expected: [Date: Decimal] = [:]
                for expense in reference.matching {
                    guard let money = expense.money, money.currency == insights.currency else { continue }
                    let key = expectedGranularity == .day
                        ? calendar.startOfDay(for: expense.paymentDate)
                        : calendar.dateInterval(of: .month, for: expense.paymentDate)!.start
                    expected[key, default: 0] += money.amount
                }
                for bucket in chart { #expect(bucket.total == (expected[bucket.start] ?? 0)) }
                #expect(Set(expected.keys).isSubset(of: Set(chart.map(\.start))))
            }

            // Day groups: newest day first, newest payment first within a day, and a partition of the matches (14.9).
            let days = snapshot.dayGroups.map(\.dayStart)
            #expect(zip(days, days.dropFirst()).allSatisfy { $0 > $1 })
            var seen = Set<UUID>()
            for group in snapshot.dayGroups {
                #expect(!group.expenses.isEmpty)
                for expense in group.expenses {
                    #expect(calendar.startOfDay(for: expense.paymentDate) == group.dayStart)
                    #expect(seen.insert(expense.id).inserted, "an expense appeared in two groups")
                }
                let dates = group.expenses.map(\.paymentDate)
                #expect(zip(dates, dates.dropFirst()).allSatisfy { $0 >= $1 })
            }
            #expect(seen == Set(reference.matching.map(\.id)))
        }
    }
}
