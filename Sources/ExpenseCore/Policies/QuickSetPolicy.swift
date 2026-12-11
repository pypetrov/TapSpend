import Foundation

/// The default quick set plus any per-card overrides (requirements 3 and 4).
///
/// A *valid* state has a default set of 1 through 7 distinct active category IDs, and every
/// card override (when present) likewise has 1 through 7 distinct active IDs. An empty
/// override never exists: it is deleted instead.
public struct QuickSetState: Hashable, Sendable {
    public var defaultCategoryIDs: [UUID]
    public var cardCategoryIDs: [UUID: [UUID]]

    public init(defaultCategoryIDs: [UUID], cardCategoryIDs: [UUID: [UUID]] = [:]) {
        self.defaultCategoryIDs = defaultCategoryIDs
        self.cardCategoryIDs = cardCategoryIDs
    }

    public func ids(for target: QuickSetTarget) -> [UUID]? {
        switch target {
        case .defaultSet: return defaultCategoryIDs
        case .card(let id): return cardCategoryIDs[id]
        }
    }
}

public enum QuickSetTarget: Hashable, Sendable {
    case defaultSet
    case card(UUID)
}

public enum QuickSetCommand: Equatable, Sendable {
    /// Appends a category to the end of a set (creating a card override if needed).
    case add(categoryID: UUID, to: QuickSetTarget)
    case remove(categoryID: UUID, from: QuickSetTarget)
    /// Replaces the order; must contain exactly the same categories.
    case reorder(QuickSetTarget, to: [UUID])
    /// Removes the category from every set because it is being archived.
    case archive(categoryID: UUID)
    /// Deletes a card's override so it falls back to the default.
    case reset(cardID: UUID)
}

public enum QuickSetError: Error, Equatable, Sendable, CustomStringConvertible {
    case atMostSeven
    case atLeastOneRequired
    case categoryNotActive
    case alreadyInSet
    case notInSet
    case invalidReorder
    case cannotArchiveOnlyDefaultCategory

    public var description: String {
        switch self {
        case .atMostSeven: return "At most 7 categories are allowed."
        case .atLeastOneRequired: return "At least 1 category is required."
        case .categoryNotActive: return "Only active categories can be used."
        case .alreadyInSet: return "That category is already in the list."
        case .notInSet: return "That category isn't in the list."
        case .invalidReorder: return "The new order must contain the same categories."
        case .cannotArchiveOnlyDefaultCategory: return "Choose another quick category before archiving this one."
        }
    }
}

public struct QuickSetPolicy: Sendable {
    public static let maximumCount = 7

    public init() {}

    /// The categories to show for a payment: the card's override when one exists, otherwise
    /// the default set (requirements 4.1 to 4.3).
    public func categories(for cardID: UUID?, in state: QuickSetState) -> [UUID] {
        if let cardID, let override = state.cardCategoryIDs[cardID], !override.isEmpty { return override }
        return state.defaultCategoryIDs
    }

    /// True when every set satisfies the 1 to 7 distinct active categories rule.
    public func isValid(_ state: QuickSetState, activeCategoryIDs: Set<UUID>) -> Bool {
        func validSet(_ ids: [UUID]) -> Bool {
            (1...Self.maximumCount).contains(ids.count) && Set(ids).count == ids.count && ids.allSatisfy(activeCategoryIDs.contains)
        }
        return validSet(state.defaultCategoryIDs) && state.cardCategoryIDs.values.allSatisfy(validSet)
    }

    /// Applies one command. A rejected command returns an error and the caller keeps the old state.
    public func apply(
        _ command: QuickSetCommand,
        to state: QuickSetState,
        activeCategoryIDs: Set<UUID>
    ) -> Result<QuickSetState, QuickSetError> {
        var next = state
        switch command {
        case .add(let categoryID, let target):
            guard activeCategoryIDs.contains(categoryID) else { return .failure(.categoryNotActive) }
            var ids = state.ids(for: target) ?? []
            guard !ids.contains(categoryID) else { return .failure(.alreadyInSet) }
            guard ids.count < Self.maximumCount else { return .failure(.atMostSeven) }
            ids.append(categoryID)
            set(&next, target, ids)

        case .remove(let categoryID, let target):
            guard var ids = state.ids(for: target), let index = ids.firstIndex(of: categoryID) else {
                return .failure(.notInSet)
            }
            guard ids.count > 1 else { return .failure(.atLeastOneRequired) }
            ids.remove(at: index)
            set(&next, target, ids)

        case .reorder(let target, let order):
            guard let ids = state.ids(for: target),
                  order.count == ids.count, Set(order) == Set(ids), Set(order).count == order.count
            else { return .failure(.invalidReorder) }
            set(&next, target, order)

        case .archive(let categoryID):
            if state.defaultCategoryIDs == [categoryID] { return .failure(.cannotArchiveOnlyDefaultCategory) }
            next.defaultCategoryIDs.removeAll { $0 == categoryID }
            for (cardID, ids) in state.cardCategoryIDs {
                let remaining = ids.filter { $0 != categoryID }
                // An override that would become empty is deleted, falling back to the default.
                next.cardCategoryIDs[cardID] = remaining.isEmpty ? nil : remaining
            }

        case .reset(let cardID):
            next.cardCategoryIDs[cardID] = nil
        }
        return .success(next)
    }

    private func set(_ state: inout QuickSetState, _ target: QuickSetTarget, _ ids: [UUID]) {
        switch target {
        case .defaultSet: state.defaultCategoryIDs = ids
        case .card(let cardID): state.cardCategoryIDs[cardID] = ids
        }
    }
}
