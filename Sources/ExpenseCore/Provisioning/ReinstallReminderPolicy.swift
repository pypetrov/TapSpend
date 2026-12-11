import Foundation

public enum ReinstallReminderState: Equatable, Sendable {
    /// At least 48 hours remain: show nothing.
    case hidden
    /// Fewer than 48 hours remain: show a reminder with the time left.
    case expiringSoon(remaining: TimeInterval)
    /// The profile has expired (or expires this instant).
    case expired
}

public enum ReinstallNotificationPlan: Equatable, Sendable {
    /// Nothing to schedule: the profile has already expired.
    case none
    /// Already inside the final 24 hours: notify right away.
    case immediately
    /// Notify at this instant, 24 hours before expiry.
    case scheduled(Date)
}

/// Pure timing rules for the weekly reinstall reminder (requirements 19.6 and 19.7).
public struct ReinstallReminderPolicy: Sendable {
    public static let reminderWindow: TimeInterval = 48 * 3600
    public static let notificationLeadTime: TimeInterval = 24 * 3600

    public init() {}

    public func state(now: Date, expiresAt: Date) -> ReinstallReminderState {
        let remaining = expiresAt.timeIntervalSince(now)
        if remaining <= 0 { return .expired }
        if remaining < Self.reminderWindow { return .expiringSoon(remaining: remaining) }
        return .hidden
    }

    public func notificationPlan(now: Date, expiresAt: Date) -> ReinstallNotificationPlan {
        guard expiresAt.timeIntervalSince(now) > 0 else { return .none }
        let fireDate = expiresAt.addingTimeInterval(-Self.notificationLeadTime)
        return fireDate <= now ? .immediately : .scheduled(fireDate)
    }
}
