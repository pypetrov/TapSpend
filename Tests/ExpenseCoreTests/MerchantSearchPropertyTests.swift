import Foundation
import PropertyBased
import Testing
@testable import ExpenseCore

/// Feature: apple-pay-expense-tracker, Property 27: Merchant search.
/// Validates: Requirements 27.9.
@Suite("Property 27: merchant search")
struct MerchantSearchPropertyTests {
    /// Merchants that mostly repeat, so several expenses share a normalized name; some have none.
    private static let merchants: [String?] = [
        nil, "", "  ", "Lidl", "LIDL  ", "lídl", "Кауфланд", "кауфланд", "Café Niño", "cafe nino", "A&B 24/7", "Shell Sofia",
    ]

    private static let expense = zip(Gen.int(in: 0...(merchants.count - 1)), TestGen.uuid).map { index, id in
        ExpenseSnapshot(id: id, merchant: merchants[index], paymentDate: Date(timeIntervalSince1970: 1_800_000_000))
    }

    /// Search text: a slice of a merchant (so matches are common) or free text.
    private static func text(seed: (Int, Int, Int), free: String) -> String {
        let sources = merchants.compactMap { $0 }
        guard seed.0 % 4 != 0, !sources.isEmpty else { return free }
        let source = sources[seed.0 % sources.count]
        return String(source.dropFirst(seed.1 % 5).prefix(seed.2 % 9))
    }

    /// A text with the same normalized form: other case, other diacritics, other spacing.
    private static func variant(of text: String, kind: Int) -> String {
        switch kind % 5 {
        case 0: return text.uppercased()
        case 1: return text.lowercased()
        case 2: return "  " + text.replacingOccurrences(of: " ", with: "   ") + "\t"
        case 3: return text.folding(options: [.diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
        default: return text
        }
    }

    @Test func theResultIsTheOrderPreservingSubsequenceOfMatchingExpenses() async {
        await propertyCheck(
            count: 200, input: Self.expense.array(of: 0...20),
            zip(Gen.int(in: 0...1_000), Gen.int(in: 0...1_000), Gen.int(in: 0...1_000)), TestGen.shortName
        ) { expenses, seed, free in
            let text = Self.text(seed: seed, free: free)
            let needle = TextNormalizer.walletOrMerchant(text)
            let result = MerchantSearch().filter(expenses, text: text)
            let expected = expenses.filter { expense in
                guard !needle.isEmpty else { return true }
                guard let merchant = expense.merchant else { return false }
                return TextNormalizer.walletOrMerchant(merchant).contains(needle)
            }
            #expect(result.map(\.id) == expected.map(\.id))
        }
    }

    @Test func emptyOrWhitespaceTextKeepsEveryExpenseAndNoMerchantMatchesOnlyThat() async {
        await propertyCheck(count: 200, input: Self.expense.array(of: 0...20), Gen.int(in: 0...3)) { expenses, kind in
            let blank = ["", " ", "\t \u{00A0}", "   \n"][kind]
            #expect(MerchantSearch().filter(expenses, text: blank).map(\.id) == expenses.map(\.id))
            let hits = MerchantSearch().filter(expenses, text: "lidl")
            #expect(hits.allSatisfy { $0.merchant != nil })
        }
    }

    @Test func aCaseDiacriticOrSpacingVariantOfTheTextFindsTheSameExpenses() async {
        await propertyCheck(
            count: 200, input: Self.expense.array(of: 0...20),
            zip(Gen.int(in: 0...1_000), Gen.int(in: 0...1_000), Gen.int(in: 0...1_000)), TestGen.shortName, Gen.int(in: 0...4)
        ) { expenses, seed, free, kind in
            let text = Self.text(seed: seed, free: free)
            let original = MerchantSearch().filter(expenses, text: text).map(\.id)
            let changed = MerchantSearch().filter(expenses, text: Self.variant(of: text, kind: kind)).map(\.id)
            #expect(original == changed)
        }
    }
}
