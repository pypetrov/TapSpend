import Foundation

/// Which categories a pending payment's notification offers as buttons, and what a tapped button does when it
/// arrives (requirement 35). Buttons and identifiers carry category UUIDs only (35.9).
public struct CategoryActionPlanner: Sendable {
    /// At most this many category buttons, before Choose (35.1).
    public static let maximumActions = 3

    public init() {}

    /// The suggested category, then the card's quick categories in their saved order, without repeats and
    /// inactive categories, cut to the first three (35.2). None for a payment without a valid amount or a
    /// possible duplicate, which only get Choose (35.3).
    public func actions(for expense: ExpenseSnapshot, suggestion: UUID?, quickSet: [UUID],
                        activeCategoryIDs: Set<UUID>) -> [UUID] {
        guard expense.money != nil, !expense.isPossibleDuplicate else { return [] }
        var chosen: [UUID] = []
        for id in [suggestion].compactMap({ $0 }) + quickSet
        where activeCategoryIDs.contains(id) && !chosen.contains(id) {
            chosen.append(id)
            if chosen.count == Self.maximumActions { break }
        }
        return chosen
    }

    /// What a category button does when it arrives, possibly long after the notification was posted.
    public func outcome(for expense: ExpenseSnapshot?, categoryID: UUID,
                        activeCategoryIDs: Set<UUID>) -> CategoryActionOutcome {
        // Filed meanwhile, or deleted: nothing changes (35.6).
        guard let expense, expense.isPending else { return .ignore }
        // Archived or deleted meanwhile: the payment stays pending with fresh buttons (35.7).
        guard activeCategoryIDs.contains(categoryID) else { return .repost }
        return .assign
    }
}

/// The result of `CategoryActionPlanner.outcome`.
public enum CategoryActionOutcome: Equatable, Sendable {
    /// File the payment under the category, with the picker's command (27.11).
    case assign
    /// Post the payment's notification again with the current buttons.
    case repost
    /// Change nothing.
    case ignore
}

/// The identifiers of the notification's category and actions. Only UUIDs identify payments and categories (35.9).
public enum NotificationActionID {
    /// Prefix of a registered notification category; the category UUIDs follow, joined by ".".
    public static let categoryPrefix = "pending.actions."
    /// Prefix of a category button; the category UUID follows.
    public static let assignPrefix = "assign."
    /// The button that opens the picker in the app.
    public static let choose = "choose"

    /// One notification category per distinct list of buttons. An empty list is the Choose-only category.
    public static func category(for categoryIDs: [UUID]) -> String {
        categoryPrefix + categoryIDs.map(\.uuidString).joined(separator: ".")
    }

    public static func assign(_ categoryID: UUID) -> String {
        assignPrefix + categoryID.uuidString
    }

    /// The category a button identifier names, or nil for Choose, the default tap or anything malformed.
    public static func assignedCategory(in actionIdentifier: String) -> UUID? {
        guard actionIdentifier.hasPrefix(assignPrefix) else { return nil }
        return UUID(uuidString: String(actionIdentifier.dropFirst(assignPrefix.count)))
    }
}
