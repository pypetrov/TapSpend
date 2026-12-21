import Foundation
import Testing
@testable import ExpenseCore

@Suite("Card aliases and merging")
struct CardAliasTests {
    private let cardA = UUID()
    private let cardB = UUID()

    /// Two cards created from payments: "Debit Mastercard" and "UBB Visa".
    private func twoCards() throws -> CardRegistry {
        let first = try #require(CardRegistry().resolving(walletName: "Debit Mastercard", newID: cardA))
        return try #require(first.registry.resolving(walletName: "UBB Visa", newID: cardB)).registry
    }

    @Test func aNewCardHasOneAliasHoldingItsWalletName() throws {
        let created = try #require(CardRegistry().resolving(walletName: "  UBB   Visa ")).card
        #expect(created.aliases == [CardAlias(walletName: "UBB Visa")])
        #expect(created.walletName == "UBB Visa")
        #expect(created.normalizedWalletName == "ubb visa")
    }

    @Test func matchingIgnoresCaseWhitespaceAndCyrillicCase() throws {
        let registry = try #require(CardRegistry().resolving(walletName: "Дебитна Карта")).registry
        let match = registry.match(walletName: "  дебитна   КАРТА ")
        #expect(match?.id == registry.cards[0].id)
        #expect(registry.match(walletName: "Дебитна") == nil)
    }

    @Test func aCardIsCreatedOnlyWhenNoAliasMatches() throws {
        let registry = try twoCards()
        #expect(registry.resolving(walletName: "debit mastercard")?.registry.cards.count == 2)
        #expect(registry.resolving(walletName: "Revolut")?.registry.cards.count == 3)
        #expect(registry.hasUniqueAliases)
    }

    @Test func mergingMovesAliasesAndKeepsTargetAttributes() throws {
        let registry = try twoCards()
        let target = try registry.renaming(id: cardB, displayName: "UBB").get().recoloring(id: cardB, colorToken: "green").get()
        let plan = try target.merging(cardA, into: cardB, targetHasQuickSet: false).get()
        #expect(plan.sourceID == cardA && plan.targetID == cardB)
        #expect(plan.registry.cards.map(\.id) == [cardB])
        let merged = plan.registry.cards[0]
        #expect(merged.aliases.map(\.walletName) == ["UBB Visa", "Debit Mastercard"])
        #expect(merged.displayName == "UBB" && merged.colorToken == "green")
        #expect(plan.registry.hasUniqueAliases)
    }

    @Test func afterAMergeEitherNameResolvesToTheTarget() throws {
        let plan = try twoCards().merging(cardA, into: cardB, targetHasQuickSet: true).get()
        for name in ["Debit Mastercard", "ubb visa"] {
            let resolved = try #require(plan.registry.resolving(walletName: name))
            #expect(resolved.card.id == cardB)
            #expect(resolved.registry.cards.count == 1)
        }
    }

    @Test func theSourceQuickSetMovesOnlyWhenTheTargetHasNone() throws {
        let registry = try twoCards()
        #expect(try registry.merging(cardA, into: cardB, targetHasQuickSet: false).get().movesQuickSet)
        #expect(try !registry.merging(cardA, into: cardB, targetHasQuickSet: true).get().movesQuickSet)
    }

    @Test func invalidMergesAreRejected() throws {
        let registry = try twoCards()
        #expect(registry.merging(cardA, into: cardA, targetHasQuickSet: false) == .failure(.sameCard))
        #expect(registry.merging(cardA, into: UUID(), targetHasQuickSet: false) == .failure(.unknownCard))
        #expect(registry.merging(UUID(), into: cardB, targetHasQuickSet: false) == .failure(.unknownCard))
        let unknown = UUID()
        #expect(registry.merging(unknown, into: unknown, targetHasQuickSet: false) == .failure(.unknownCard))
    }

    @Test func theUniquenessCheckDetectsAnAliasOnTwoCards() {
        let clash = CardRegistry(cards: [CardSnapshot(walletName: "UBB Visa"), CardSnapshot(walletName: " ubb  VISA ")])
        #expect(!clash.hasUniqueAliases)
    }

    @Test func removingDropsTheCardAndItsAliases() throws {
        let registry = try twoCards()
        let removed = try registry.removing(cardA).get()
        #expect(removed.cards.map(\.id) == [cardB])
        #expect(removed.match(walletName: "Debit Mastercard") == nil)
        #expect(removed.resolving(walletName: "Debit Mastercard")?.card.id != cardA)
        #expect(registry.removing(UUID()) == .failure(.unknownCard))
    }
}
