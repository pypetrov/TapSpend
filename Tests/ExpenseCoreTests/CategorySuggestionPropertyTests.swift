import Foundation
import PropertyBased
import Testing
@testable import ExpenseCore

/// Feature: apple-pay-expense-tracker, Property 8: Category suggestion recency and visibility.
/// Validates: Requirements 10.7, 10.8.
@Suite("Property 8: category suggestion recency and visibility")
struct CategorySuggestionPropertyTests {
    private static let categories: [UUID] = (0..<6).map { _ in UUID() }
    private static let merchantSpellings: [[String]] = [
        ["Lidl", " LIDL ", "lidl"], ["Billa", "BILLA", " billa"], ["Shell", "shell  "], ["Café Nero", "CAFE NERO"],
    ]
    private static let base = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func suggestsTheNewestMatchAndShowsItExactlyOnce() async {
        // Each entry: merchant, spelling, category, whether it was ever categorised.
        let entry = zip(Gen.int(in: 0...3), Gen.int(in: 0...2), Gen.int(in: 0...5), Gen.bool)
        let quickSet = Gen.int(in: 0...5).array(of: 1...6).map { TestGen.unique($0).map { Self.categories[$0] } }
        await propertyCheck(
            count: 500,
            input: entry.array(of: 0...14), Gen.int(in: 0...3), Gen.int(in: 0...2), Gen.int(in: 0...100_000), quickSet
        ) { entries, targetMerchant, targetSpelling, seed, quick in
            // Distinct categorisation times (the index), delivered in shuffled order.
            let history = TestGen.shuffled(Array(entries.enumerated()), seed: seed).map { index, e -> ExpenseSnapshot in
                let spellings = Self.merchantSpellings[e.0]
                return ExpenseSnapshot(
                    merchant: spellings[e.1 % spellings.count],
                    paymentDate: Self.base,
                    categorizedAt: e.3 ? Self.base.addingTimeInterval(TimeInterval(index)) : nil,
                    categoryID: e.3 ? Self.categories[e.2] : nil
                )
            }
            let spellings = Self.merchantSpellings[targetMerchant]
            let merchant = spellings[targetSpelling % spellings.count]

            // Reference: among categorised entries for this merchant, the one with the latest time.
            let expected = entries.enumerated()
                .filter { $0.element.0 == targetMerchant && $0.element.3 }
                .max { $0.offset < $1.offset }
                .map { Self.categories[$0.element.2] }

            let suggestion = CategorySuggester().suggestion(merchant: merchant, history: history)
            #expect(suggestion == expected)

            let projection = PickerProjection(quickSet: quick, suggestion: suggestion)
            if let suggestion {
                #expect(projection.categoryIDs.filter { $0 == suggestion }.count == 1)
                #expect(projection.suggestedID == suggestion)
                if quick.contains(suggestion) {
                    #expect(projection.categoryIDs == quick)
                } else {
                    #expect(projection.categoryIDs == quick + [suggestion])
                }
            } else {
                #expect(projection.categoryIDs == quick)
                #expect(projection.suggestedID == nil)
            }
        }
    }
}
