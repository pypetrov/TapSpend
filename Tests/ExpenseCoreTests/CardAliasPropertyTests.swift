import Foundation
import PropertyBased
import Testing
@testable import ExpenseCore

/// Feature: apple-pay-expense-tracker, Property 18: Card alias resolution and merge conservation.
/// Validates: Requirements 8.3, 24.1, 24.2, 24.3, 24.4, 24.7, 24.8, 24.9, 24.10, 24.11, 24.12.
@Suite("Property 18: card alias resolution and merge conservation")
struct CardAliasPropertyTests {
    /// Fixed product and Cyrillic names, so generated registries often hold realistic aliases.
    static let pool = ["Debit Mastercard", "UBB Visa", "Дебитна Карта", "Кредитна карта", "Revolut",
                       "Visa Classic", "Mastercard Gold", "Éclair Card", "Я Дебит", "Apple Card"]

    typealias AliasSpec = (choice: Int, random: String)
    typealias VariantSpec = (alias: Int, kind: Int, seed: Int)
    typealias MergeSpec = (kind: Int, source: Int, target: Int, quickSet: Bool)

    static let aliasSpec = zip(Gen.int(in: 0...(pool.count + 3)), NormalizationPropertyTests.baseName)
    static let cardSpec = aliasSpec.array(of: 1...3)
    static let variantSpec = zip(Gen.int(in: 0...100), Gen.int(in: 0...6), Gen.int(in: 0...1000))
    static let mergeSpec = zip(Gen.int(in: 0...5), Gen.int(in: 0...5), Gen.int(in: 0...5), Gen.bool)
    static let registryInput = zip(cardSpec.array(of: 1...6), Gen.int(in: 0...5).array(of: 0...12))
    static let probeInput = zip(variantSpec.array(of: 1...6), NormalizationPropertyTests.baseName, Gen.int(in: 0...3))
    static let mergeInput = mergeSpec.array(of: 0...4)

    /// A registry with pairwise distinct normalised aliases, the cards' attributes included.
    static func registry(from specs: [[AliasSpec]]) -> CardRegistry {
        var seen = Set<String>()
        var cards: [CardSnapshot] = []
        for spec in specs {
            var aliases: [CardAlias] = []
            for (choice, random) in spec {
                let name = choice < pool.count ? pool[choice] : random
                let key = TextNormalizer.walletOrMerchant(name)
                if !key.isEmpty, seen.insert(key).inserted { aliases.append(CardAlias(walletName: name)) }
            }
            guard let first = aliases.first else { continue }
            cards.append(CardSnapshot(id: UUID(), alias: first, additionalAliases: Array(aliases.dropFirst()),
                                      displayName: "Card \(cards.count)", colorToken: "color\(cards.count)"))
        }
        return CardRegistry(cards: cards)
    }

    /// Wallet names that are equivalent spellings of an alias, with the card that owns it.
    struct Probe { var name: String; var alias: String; var owner: UUID }

    /// Every variant must resolve to the owner of its alias; unrelated names resolve to a new card.
    static func checkResolution(_ registry: CardRegistry, probes: [Probe], unrelated: String) {
        let keys = registry.cards.flatMap { $0.aliases.map { TextNormalizer.walletOrMerchant($0.walletName) } }
        #expect(Set(keys).count == keys.count && !keys.contains(""))
        #expect(registry.hasUniqueAliases)
        // The uniqueness check must see an equivalent spelling of an alias on a second card.
        if let probe = probes.first {
            let clash = CardRegistry(cards: registry.cards + [CardSnapshot(walletName: probe.name)])
            #expect(!clash.hasUniqueAliases)
        }
        for probe in probes {
            #expect(registry.match(walletName: probe.name)?.id == probe.owner, "'\(probe.name)' of '\(probe.alias)'")
            guard let resolved = registry.resolving(walletName: probe.name) else {
                Issue.record("'\(probe.name)' must resolve"); continue
            }
            #expect(resolved.card.id == probe.owner)
            #expect(resolved.registry == registry)
        }
        let key = TextNormalizer.walletOrMerchant(unrelated)
        let owned = registry.cards.first { $0.aliases.contains { $0.normalized == key } }
        let result = registry.resolving(walletName: unrelated)
        if key.isEmpty {
            #expect(result == nil)
        } else if let owned {
            #expect(result?.card.id == owned.id)
            #expect(result?.registry == registry)
        } else if let result {
            #expect(result.registry.cards.count == registry.cards.count + 1)
            #expect(result.registry.cards.dropLast().elementsEqual(registry.cards))
            #expect(result.card.aliases == [CardAlias(walletName: TextNormalizer.collapseWhitespace(unrelated))])
            #expect(!registry.cards.contains { $0.id == result.card.id })
            #expect(result.registry.hasUniqueAliases)
        } else {
            Issue.record("'\(unrelated)' must create a card")
        }
    }

    @Test func aliasResolutionAndMergeConservation() async {
        await propertyCheck(count: 500, input: Self.registryInput, Self.probeInput, Self.mergeInput) { registryPart, probePart, mergeInput in
            let (cardSpecs, expensePicks) = registryPart
            let (variantSpecs, unrelatedName, unrelatedKind) = probePart
            let merges = mergeInput
            var registry = Self.registry(from: cardSpecs)
            guard !registry.cards.isEmpty else { return }
            #expect(registry.hasUniqueAliases)

            // Alias ownership as the test tracks it: raw alias name -> owning card.
            var owners: [(alias: String, owner: UUID)] = registry.cards.flatMap { card in
                card.aliases.map { ($0.walletName, card.id) }
            }
            let probeSpecs = variantSpecs
            func probes() -> [Probe] {
                probeSpecs.map { spec in
                    let entry = owners[spec.0 % owners.count]
                    return Probe(name: NormalizationPropertyTests.variant(of: entry.alias, kind: spec.1, seed: spec.2),
                                 alias: entry.alias, owner: entry.owner)
                }
            }
            let unrelated = unrelatedKind == 0 ? owners[0].alias.uppercased() : unrelatedName
            Self.checkResolution(registry, probes: probes(), unrelated: unrelated)

            // Expenses as (expenseID, cardID) pairs.
            var expenses: [(id: UUID, cardID: UUID)] = expensePicks.enumerated().map { index, pick in
                (UUID(), registry.cards[pick % registry.cards.count].id)
            }

            for merge in merges {
                let cards = registry.cards
                let unknownA = UUID(), unknownB = UUID()
                let existingSource = cards[merge.1 % cards.count].id
                let existingTarget = cards[merge.2 % cards.count].id
                let (source, target): (UUID, UUID)
                switch merge.0 {
                case 0: (source, target) = (existingSource, existingSource)   // self-merge
                case 1: (source, target) = (unknownA, existingTarget)
                case 2: (source, target) = (existingSource, unknownA)
                case 3: (source, target) = (unknownA, unknownA)
                case 4: (source, target) = (unknownA, unknownB)
                default: (source, target) = (existingSource, existingTarget)
                }
                let result = registry.merging(source, into: target, targetHasQuickSet: merge.3)
                let known = Set(cards.map(\.id))

                guard known.contains(source), known.contains(target) else {
                    #expect(result == .failure(.unknownCard))
                    continue
                }
                if source == target {
                    #expect(result == .failure(.sameCard))
                    continue
                }
                guard case .success(let plan) = result else {
                    Issue.record("merge of distinct existing cards failed: \(result)"); continue
                }
                let before = registry
                let oldTarget = before.card(id: target)!
                let oldSource = before.card(id: source)!

                // Plan fields.
                #expect(plan.sourceID == source && plan.targetID == target)
                #expect(plan.movesQuickSet == !merge.3)

                // Target attributes and position; the source is gone.
                let after = plan.registry
                #expect(after.hasUniqueAliases)
                #expect(after.card(id: source) == nil)
                #expect(after.cards.map(\.id) == before.cards.map(\.id).filter { $0 != source })
                let newTarget = after.card(id: target)
                #expect(newTarget?.id == oldTarget.id)
                #expect(newTarget?.displayName == oldTarget.displayName)
                #expect(newTarget?.colorToken == oldTarget.colorToken)
                #expect(newTarget?.aliases == oldTarget.aliases + oldSource.aliases)
                for card in after.cards where card.id != target { #expect(card == before.card(id: card.id)) }

                // Expense conservation: the same IDs, every source expense on the target, others untouched.
                let moved = expenses.map { ($0.id, $0.cardID == source ? target : $0.cardID) }
                #expect(Set(moved.map(\.0)) == Set(expenses.map(\.id)))
                #expect(moved.count == expenses.count)
                #expect(!moved.contains { $0.1 == source })
                for (old, new) in zip(expenses, moved) {
                    #expect(new.1 == (old.cardID == source ? target : old.cardID))
                }
                expenses = moved.map { (id: $0.0, cardID: $0.1) }
                #expect(Set(expenses.map(\.cardID)).isSubset(of: Set(after.cards.map(\.id))))

                // Resolution: owners follow the merge.
                owners = owners.map { $0.owner == source ? ($0.alias, target) : $0 }
                registry = after
                Self.checkResolution(registry, probes: probes(), unrelated: unrelated)

                // Invalid merges after a success leave the new registry unchanged.
                #expect(registry.merging(source, into: target, targetHasQuickSet: merge.3) == .failure(.unknownCard))
            }
        }
    }
}
