import Foundation
import PropertyBased
import Testing
@testable import ExpenseCore

/// Feature: apple-pay-expense-tracker, Property 31: Notification category actions.
/// Validates: Requirements 35.1, 35.2, 35.3, 35.6, 35.7.
@Suite("Property 31: notification category actions")
struct CategoryActionPropertyTests {
    /// A small pool, so suggestions repeat quick-set entries and inactive ones fall at the front, middle and end.
    private static let pool: [UUID] = (0..<8).map { _ in UUID() }
    private static let planner = CategoryActionPlanner()

    @Test func theButtonsAreTheFirstThreeDistinctActiveCategoriesOfTheSuggestionThenTheQuickSet() async {
        await propertyCheck(
            count: 300,
            input: Gen.int(in: -1...7), Gen.int(in: 0...7).array(of: 0...7), Gen.bool.array(of: 8),
            zip(Gen.bool, Gen.bool, Gen.int(in: 0...7))
        ) { suggestionIndex, quickIndexes, activeFlags, flags in
            let (hasAmount, duplicate, categoryIndex) = flags
            let active = Set(Self.pool.indices.filter { activeFlags[$0] }.map { Self.pool[$0] })
            let suggestion = suggestionIndex < 0 ? nil : Self.pool[suggestionIndex]
            // The quick set is stored without repeats; the suggestion may be one of its entries.
            let quickSet = TestGen.unique(quickIndexes).map { Self.pool[$0] }
            let expense = ExpenseSnapshot(money: hasAmount ? Money(amount: 1, currency: .eur) : nil,
                                          paymentDate: Date(timeIntervalSince1970: 1_800_000_000),
                                          isPossibleDuplicate: duplicate)
            let actions = Self.planner.actions(for: expense, suggestion: suggestion, quickSet: quickSet,
                                               activeCategoryIDs: active)

            // Reference: walk the candidates by index and keep the active ones not seen before.
            var expected: [UUID] = []
            if hasAmount && !duplicate {
                for candidate in ([suggestion].compactMap { $0 } + quickSet) {
                    if expected.count < 3, active.contains(candidate), !expected.contains(candidate) {
                        expected.append(candidate)
                    }
                }
            }
            #expect(actions == expected)
            #expect(actions.count <= CategoryActionPlanner.maximumActions)

            // An action changes a stored value only for a pending payment and an active category.
            let category = Self.pool[categoryIndex]
            let filed = ExpenseSnapshot(money: expense.money, paymentDate: expense.paymentDate, categoryID: Self.pool[0])
            #expect(Self.planner.outcome(for: filed, categoryID: category, activeCategoryIDs: active) == .ignore)
            #expect(Self.planner.outcome(for: nil, categoryID: category, activeCategoryIDs: active) == .ignore)
            #expect(Self.planner.outcome(for: expense, categoryID: category, activeCategoryIDs: active)
                    == (active.contains(category) ? .assign : .repost))
        }
    }
}
