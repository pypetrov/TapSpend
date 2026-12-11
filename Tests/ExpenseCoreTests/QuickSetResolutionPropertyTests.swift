import Foundation
import PropertyBased
import Testing
@testable import ExpenseCore

/// Feature: apple-pay-expense-tracker, Property 3: Quick-category resolution.
/// Validates: Requirements 4.1, 4.2, 4.3.
@Suite("Property 3: quick-category resolution")
struct QuickSetResolutionPropertyTests {
    @Test func aCardOverrideWinsAndEverythingElseFallsBackToTheDefault() async {
        let policy = QuickSetPolicy()
        // Index 0...2 are known cards, 3 is a card with no override, 4 means "no card".
        await propertyCheck(count: 300, input: QuickSetFixtures.state, Gen.int(in: 0...4), TestGen.uuid) { state, choice, unknownCard in
            let card: UUID?
            switch choice {
            case 0...2: card = QuickSetFixtures.cards[choice]
            case 3: card = unknownCard
            default: card = nil
            }
            let resolved = policy.categories(for: card, in: state)
            if let card, let override = state.cardCategoryIDs[card] {
                #expect(resolved == override)
            } else {
                #expect(resolved == state.defaultCategoryIDs)
            }
            #expect(!resolved.isEmpty)
        }
    }
}
