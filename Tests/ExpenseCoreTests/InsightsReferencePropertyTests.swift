import Foundation
import PropertyBased
import Testing
@testable import ExpenseCore

/// Feature: apple-pay-expense-tracker, Property 13: Insights reference-model equivalence and conservation.
/// Validates: Requirements 14.1, 14.2, 14.3, 14.4, 14.5, 14.6, 14.7, 14.11.
@Suite("Property 13: insights reference-model equivalence and conservation")
struct InsightsReferencePropertyTests {
    @Test func theAggregatorMatchesTheReferenceModel() async {
        await propertyCheck(
            count: 500,
            input: InsightsGen.expense.array(of: 0...25), InsightsGen.query, Gen.int(in: 0...(CalendarFixtures.zones.count - 1))
        ) { expenses, query, zoneIndex in
            let calendar = CalendarFixtures.calendar(CalendarFixtures.zones[zoneIndex])
            let snapshot = InsightsAggregator().aggregate(expenses: expenses, query: query, calendar: calendar)
            let reference = InsightsReference(expenses: expenses, query: query)

            // Membership of the list, and only currencies that have an amount appear (14.1, 14.2, 14.6, 14.11).
            #expect(snapshot.matchingExpenseCount == reference.matching.count)
            #expect(snapshot.currencies.map(\.currency) == reference.currencies)

            for insights in snapshot.currencies {
                let code = insights.currency
                guard let totals = reference.totalByCurrency[code],
                      let categories = reference.categoryByCurrency[code],
                      let cards = reference.cardByCurrency[code] else {
                    Issue.record("reference has no data for \(code)"); continue
                }

                // Per-currency total and count (14.3).
                #expect(insights.total == totals.total)
                #expect(insights.count == totals.count)

                // Category breakdown: same rows, totals, counts and shares (14.4, 14.5).
                #expect(insights.categoryRows.count == categories.count)
                for row in insights.categoryRows {
                    #expect(categories[row.key]?.total == row.total)
                    #expect(categories[row.key]?.count == row.count)
                    #expect(row.share == row.total / totals.total)
                }
                if query.categoryID != nil {
                    #expect(!insights.categoryRows.contains { $0.key == .uncategorized })
                }

                // Card breakdown (14.7).
                #expect(insights.cardRows.count == cards.count)
                for row in insights.cardRows {
                    #expect(cards[row.key]?.total == row.total)
                    #expect(cards[row.key]?.count == row.count)
                }

                // Descending order by total.
                let categoryTotals = insights.categoryRows.map(\.total)
                let cardTotals = insights.cardRows.map(\.total)
                #expect(categoryTotals == categoryTotals.sorted(by: >))
                #expect(cardTotals == cardTotals.sorted(by: >))

                // Conservation: each breakdown adds back up to the currency total, never mixing currencies.
                #expect(insights.categoryRows.reduce(Decimal(0)) { $0 + $1.total } == insights.total)
                #expect(insights.cardRows.reduce(Decimal(0)) { $0 + $1.total } == insights.total)
                #expect(insights.categoryRows.reduce(0) { $0 + $1.count } == insights.count)
            }
        }
    }

    /// Payments placed exactly on, and one minute either side of, the start and end instants:
    /// the period includes its start and excludes its end (requirement 14.2).
    @Test func paymentsOnThePeriodEdgesFollowTheHalfOpenRule() async {
        let edge = zip(Gen.int(in: 0...5), Gen.int(in: 1...5_000))                       // which edge, amount in cents
        await propertyCheck(count: 500, input: edge.array(of: 1...12), InsightsGen.query) { edges, query in
            let offsets: [(Date, Int)] = [
                (query.interval.start, -60), (query.interval.start, 0), (query.interval.start, 60),
                (query.interval.end, -60), (query.interval.end, 0), (query.interval.end, 60),
            ]
            let expenses = edges.map { choice, cents in
                ExpenseSnapshot(
                    money: Money(amount: Decimal(sign: .plus, exponent: -2, significand: Decimal(cents)), currency: .eur),
                    paymentDate: offsets[choice].0.addingTimeInterval(TimeInterval(offsets[choice].1))
                )
            }
            let unfiltered = InsightsQuery(interval: query.interval)
            let snapshot = InsightsAggregator().aggregate(expenses: expenses, query: unfiltered, calendar: CalendarFixtures.calendar("Europe/Sofia"))

            var expectedTotal = Decimal(0)
            var expectedCount = 0
            // Judged on the date itself: in a one-minute window, "start + 60 s" is the end and is excluded.
            for expense in expenses {
                let date = expense.paymentDate
                let included = date >= query.interval.start && date < query.interval.end
                if included, let money = expense.money { expectedTotal += money.amount; expectedCount += 1 }
            }
            #expect(snapshot.currencies.first?.total ?? 0 == expectedTotal)
            #expect(snapshot.currencies.first?.count ?? 0 == expectedCount)
        }
    }

    @Test func anExpenseWithoutAnAmountChangesNoTotal() async {
        await propertyCheck(count: 200, input: InsightsGen.expense.array(of: 0...20), InsightsGen.query) { expenses, query in
            let calendar = CalendarFixtures.calendar("Europe/Sofia")
            var amountless = expenses
            // Add an expense with no amount inside the window: totals and breakdowns must not move.
            amountless.append(ExpenseSnapshot(paymentDate: query.interval.start.addingTimeInterval(1), cardID: query.cardID, categoryID: query.categoryID))
            let before = InsightsAggregator().aggregate(expenses: expenses, query: query, calendar: calendar)
            let after = InsightsAggregator().aggregate(expenses: amountless, query: query, calendar: calendar)
            #expect(before.currencies == after.currencies)
        }
    }
}
