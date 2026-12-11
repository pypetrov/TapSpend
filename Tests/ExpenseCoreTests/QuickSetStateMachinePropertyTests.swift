import Foundation
import PropertyBased
import Testing
@testable import ExpenseCore

/// Feature: apple-pay-expense-tracker, Property 2: Quick-set state-machine invariant.
/// Validates: Requirements 3.1, 3.2, 3.3, 3.4, 3.6, 3.7, 4.4, 4.6.
@Suite("Property 2: quick-set state-machine invariant")
struct QuickSetStateMachinePropertyTests {
    typealias Step = (kind: Int, category: Int, target: Int, seed: Int)

    static let steps = zip(Gen.int(in: 0...5), Gen.int(in: 0...13), Gen.int(in: 0...3), Gen.int(in: 0...1_000_000))
        .map { (kind: $0, category: $1, target: $2, seed: $3) }
        .array(of: 0...30)

    private static func target(_ index: Int) -> QuickSetTarget {
        index == 3 ? .defaultSet : .card(QuickSetFixtures.cards[index])
    }

    @Test func everyAcceptedCommandKeepsTheInvariantsAndEveryRejectionMatchesTheRules() async {
        let policy = QuickSetPolicy()
        await propertyCheck(count: 500, input: QuickSetFixtures.state, Self.steps) { initial, steps in
            var state = initial
            var active = QuickSetFixtures.activePool
            #expect(policy.isValid(state, activeCategoryIDs: active))

            for step in steps {
                let category = QuickSetFixtures.pool[step.category]
                let target = Self.target(step.target)
                let current = state.ids(for: target)

                // Build the command and, from the rules alone, whether it must be accepted.
                let command: QuickSetCommand
                let mustAccept: Bool
                switch step.kind {
                case 0:
                    command = .add(categoryID: category, to: target)
                    let ids = current ?? []
                    mustAccept = active.contains(category) && !ids.contains(category) && ids.count < 7
                case 1:
                    command = .remove(categoryID: category, from: target)
                    mustAccept = (current?.contains(category) ?? false) && (current?.count ?? 0) > 1
                case 2:
                    let order = TestGen.shuffled(current ?? [], seed: step.seed)
                    command = .reorder(target, to: order)
                    mustAccept = current != nil
                case 3:
                    command = .archive(categoryID: category)
                    mustAccept = state.defaultCategoryIDs != [category]
                case 4:
                    command = .reset(cardID: QuickSetFixtures.cards[step.target % 3])
                    mustAccept = true
                default:
                    // A reorder that is not a permutation: wrong length or a foreign member.
                    var order = current ?? []
                    if step.seed % 2 == 0, !order.isEmpty { order.removeLast() } else { order.append(UUID()) }
                    command = .reorder(target, to: order)
                    mustAccept = false
                }

                let result = policy.apply(command, to: state, activeCategoryIDs: active)
                switch result {
                case .failure:
                    #expect(!mustAccept, "rejected \(command)")
                case .success(let next):
                    #expect(mustAccept, "accepted \(command)")

                    switch command {
                    case .add(let id, _):
                        #expect(next.ids(for: target) == (current ?? []) + [id])
                    case .remove(let id, _):
                        #expect(next.ids(for: target) == current?.filter { $0 != id })
                    case .reorder(_, let order):
                        #expect(next.ids(for: target) == order)
                        #expect(Set(order) == Set(current ?? []))           // membership preserved
                    case .archive(let id):
                        active.remove(id)
                        #expect(!next.defaultCategoryIDs.contains(id))
                        for (card, ids) in next.cardCategoryIDs { #expect(!ids.contains(id), "card \(card)") }
                        // An override disappears exactly when archiving would have emptied it.
                        for (card, before) in state.cardCategoryIDs {
                            let remaining = before.filter { $0 != id }
                            #expect(next.cardCategoryIDs[card] == (remaining.isEmpty ? nil : remaining))
                        }
                    case .reset(let card):
                        #expect(next.cardCategoryIDs[card] == nil)
                    }

                    // The invariants hold after every accepted command.
                    #expect(policy.isValid(next, activeCategoryIDs: active))
                    #expect(!next.defaultCategoryIDs.isEmpty)
                    state = next
                }
            }
        }
    }
}
