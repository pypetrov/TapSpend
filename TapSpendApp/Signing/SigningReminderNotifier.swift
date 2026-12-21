import ExpenseCore
import Foundation

/// Keeps exactly one `signing-expiry` local notification, asking the user to reinstall (requirement 19.7).
struct SigningReminderNotifier: Sendable {
    /// Separate from the `pending.<UUID>` identifiers, so filing a payment never touches it.
    static let identifier = "signing-expiry"

    let center: any NotificationCentering
    var policy = ReinstallReminderPolicy()

    /// Replaces the notification for `status`: 24 hours before expiry, or at once inside that window.
    /// With no status or an expired one, the waiting notification is removed. Does nothing about
    /// scheduling when the user has not allowed notifications.
    func sync(status: SigningStatus?, now: Date) async {
        guard let status, let request = request(for: status, now: now) else {
            await center.removePending(identifiers: [Self.identifier])
            return
        }
        guard await center.permission().isAllowed else { return }
        // Removed first, so a notification that is still waiting cannot fire next to an immediate one.
        await center.removePending(identifiers: [Self.identifier])
        try? await center.add(request)
    }

    private func request(for status: SigningStatus, now: Date) -> LocalNotificationRequest? {
        let fireDate: Date?
        switch policy.notificationPlan(now: now, expiresAt: status.expiresAt) {
        case .none: return nil
        case .immediately: fireDate = nil
        case .scheduled(let date): fireDate = date
        }
        return LocalNotificationRequest(
            identifier: Self.identifier,
            title: String(localized: "signing.notification.title"),
            body: String(localized: "signing.notification.body"),
            userInfo: [:],
            fireDate: fireDate
        )
    }
}
