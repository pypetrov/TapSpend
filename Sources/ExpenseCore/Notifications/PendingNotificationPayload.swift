import Foundation

/// How a pending payment is addressed in a local notification, and how a tapped notification is
/// read back. The only payment data a notification carries is the expense UUID (design:
/// "Notifications and pending badge"); amounts, merchants and cards appear only in the visible text.
public enum PendingNotificationPayload {
    /// Prefix of every pending-payment request identifier. Other notifications (for example the
    /// signing reminder) use different identifiers and are never touched by pending cleanup.
    public static let identifierPrefix = "pending."
    /// The single `userInfo` key. Its value is the lowercase-insensitive UUID string.
    public static let userInfoKey = "expenseID"

    /// One identifier per payment, so posting again for the same payment replaces the old one.
    public static func identifier(for expenseID: UUID) -> String {
        identifierPrefix + expenseID.uuidString
    }

    /// The `userInfo` to attach to the notification: the UUID and nothing else.
    public static func userInfo(for expenseID: UUID) -> [String: String] {
        [userInfoKey: expenseID.uuidString]
    }

    /// The payment a notification points to, or nil if it carries no valid UUID. Reads `userInfo`
    /// first and falls back to the request identifier. Never traps on malformed input.
    public static func expenseID(userInfo: [AnyHashable: Any], identifier: String) -> UUID? {
        if let text = userInfo[userInfoKey] as? String, let id = UUID(uuidString: text) {
            return id
        }
        guard identifier.hasPrefix(identifierPrefix) else { return nil }
        return UUID(uuidString: String(identifier.dropFirst(identifierPrefix.count)))
    }
}

/// The number shown on the app icon (requirement 11.4).
public enum PendingBadge {
    /// Equal to the number of pending payments. A count that cannot be shown (negative) is 0, and
    /// very large counts are capped so they stay a valid badge value.
    public static func value(forPendingCount count: Int) -> Int {
        min(max(count, 0), 99_999)
    }
}
