import Foundation

/// The categories being chosen for the default quick set while the user taps (requirements 1.3, 3.1).
///
/// Keeps the 1-to-7 rule visible to the screen (`isFull`, `canSave`) and turns the final choice into
/// the quick-set commands the repository already validates, so onboarding has no second code path
/// for changing a quick set.
public struct QuickSetSelection: Equatable, Sendable {
    /// Chosen categories in the order they will be shown.
    public private(set) var ids: [UUID]

    /// Repeats are dropped and anything beyond the seventh category is ignored.
    public init(_ ids: [UUID]) {
        var seen = Set<UUID>()
        self.ids = ids.filter { seen.insert($0).inserted }.prefix(QuickSetPolicy.maximumCount).map { $0 }
    }

    public func contains(_ id: UUID) -> Bool { ids.contains(id) }

    public var isFull: Bool { ids.count >= QuickSetPolicy.maximumCount }

    /// A quick set needs at least one category.
    public var canSave: Bool { !ids.isEmpty }

    /// Adds a category that is not chosen, or removes one that is. Returns false (and changes
    /// nothing) when the category cannot be added because seven are already chosen.
    @discardableResult
    public mutating func toggle(_ id: UUID) -> Bool {
        if let index = ids.firstIndex(of: id) {
            ids.remove(at: index)
            return true
        }
        guard !isFull else { return false }
        ids.append(id)
        return true
    }

    /// Commands that turn the stored default set `current` into this selection, in this order.
    ///
    /// Every step keeps the set within 1 to 7 categories, so a command is never refused because of
    /// an intermediate state: categories are added while there is room and removed otherwise. An
    /// empty selection produces no commands because a quick set may not be empty.
    public func commands(from current: [UUID]) -> [QuickSetCommand] {
        guard canSave else { return [] }
        var working = current
        var toAdd = ids.filter { !current.contains($0) }
        var toRemove = current.filter { !ids.contains($0) }
        var commands: [QuickSetCommand] = []
        while !toAdd.isEmpty || !toRemove.isEmpty {
            if !toAdd.isEmpty, working.count < QuickSetPolicy.maximumCount {
                let id = toAdd.removeFirst()
                working.append(id)
                commands.append(.add(categoryID: id, to: .defaultSet))
            } else {
                // Unreachable for a valid `current`; stops instead of looping on a damaged one.
                guard !toRemove.isEmpty else { break }
                let id = toRemove.removeFirst()
                working.removeAll { $0 == id }
                commands.append(.remove(categoryID: id, from: .defaultSet))
            }
        }
        if working != ids {
            commands.append(.reorder(.defaultSet, to: ids))
        }
        return commands
    }
}
