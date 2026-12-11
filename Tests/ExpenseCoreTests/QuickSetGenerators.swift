import Foundation
import PropertyBased
@testable import ExpenseCore

/// Shared setup for the quick-set properties: a fixed pool of 14 category IDs (the first 12 are
/// active, the last two never are) and three cards.
enum QuickSetFixtures {
    static let pool: [UUID] = (0..<14).map { _ in UUID() }
    static let activePool: Set<UUID> = Set(pool.prefix(12))
    static let cards: [UUID] = (0..<3).map { _ in UUID() }

    /// 1 to 7 distinct IDs drawn from the active part of the pool.
    static let nonEmptySet = Gen.int(in: 0...11).array(of: 1...7).map { TestGen.unique($0).map { pool[$0] } }
    /// 0 to 7 distinct IDs; empty means "no override".
    static let optionalSet = Gen.int(in: 0...11).array(of: 0...7).map { TestGen.unique($0).map { pool[$0] } }

    /// A valid starting state: nonempty default plus up to three overrides.
    static let state = zip(nonEmptySet, optionalSet, optionalSet, optionalSet).map { defaults, a, b, c -> QuickSetState in
        var overrides: [UUID: [UUID]] = [:]
        for (card, ids) in zip(cards, [a, b, c]) where !ids.isEmpty { overrides[card] = ids }
        return QuickSetState(defaultCategoryIDs: defaults, cardCategoryIDs: overrides)
    }
}
