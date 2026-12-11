import Foundation
import PropertyBased
import Testing
@testable import ExpenseCore

/// Feature: apple-pay-expense-tracker, Property 6: Wallet and merchant normalization.
/// Validates: Requirements 8.3, 8.7.
@Suite("Property 6: wallet and merchant normalization")
struct NormalizationPropertyTests {
    /// Names made of letters and spaces that still contain something after trimming.
    static let baseName = Gen.int(in: 0...19).array(of: 1...12).map { indexes in
        indexes.map { TestGen.namePieces[$0] }.joined()
    }.filter { !TextNormalizer.walletOrMerchant($0).isEmpty }

    /// An equivalent spelling: case, whitespace, decomposition and accents changed.
    static func variant(of name: String, kind: Int, seed: Int) -> String {
        let spaces = [" ", "  ", "\t", "\u{00A0}", " \n "]
        switch kind {
        case 0: return name.uppercased()
        case 1: return name.lowercased()
        case 2: return spaces[seed % spaces.count] + name + spaces[(seed / 5) % spaces.count]
        case 3:
            // Widen every gap between words.
            return name.split(separator: " ", omittingEmptySubsequences: false)
                .joined(separator: spaces[seed % spaces.count] + " ")
        case 4: return name.decomposedStringWithCanonicalMapping
        case 5: return name.folding(options: .diacriticInsensitive, locale: Locale(identifier: "en_US_POSIX"))
        default:
            return "  " + name.decomposedStringWithCanonicalMapping.uppercased() + "\t"
        }
    }

    @Test func equivalentSpellingsNormaliseIdentically() async {
        await propertyCheck(count: 500, input: Self.baseName, Gen.int(in: 0...6), Gen.int(in: 0...1000)) { name, kind, seed in
            let other = Self.variant(of: name, kind: kind, seed: seed)
            #expect(TextNormalizer.walletOrMerchant(other) == TextNormalizer.walletOrMerchant(name),
                    "'\(name)' vs '\(other)'")
        }
    }

    @Test func normalisingIsIdempotent() async {
        await propertyCheck(count: 500, input: TestGen.name) { text in
            let once = TextNormalizer.walletOrMerchant(text)
            #expect(TextNormalizer.walletOrMerchant(once) == once)
            let category = TextNormalizer.categoryName(text)
            #expect(TextNormalizer.categoryName(category) == category)
        }
    }

    @Test func aRegistryHoldsAtMostOneCardPerEquivalentWalletName() async {
        await propertyCheck(count: 500, input: Self.baseName, Gen.int(in: 0...6), Gen.int(in: 0...1000)) { name, kind, seed in
            let other = Self.variant(of: name, kind: kind, seed: seed)
            guard let registry = try? CardRegistry().adding(walletName: name).get() else {
                Issue.record("a non-empty name must register"); return
            }
            guard case .failure(.duplicateWalletName(let existing)) = registry.adding(walletName: other) else {
                Issue.record("'\(other)' should be rejected as a duplicate of '\(name)'"); return
            }
            #expect(existing == registry.cards[0].id)
            // Capturing with the equivalent name links to the same card instead of registering another.
            let resolved = registry.resolving(walletName: other)
            #expect(resolved?.card.id == registry.cards[0].id)
            #expect(resolved?.registry.cards.count == 1)
        }
    }
}
