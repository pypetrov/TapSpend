import ExpenseCore
import Foundation
@preconcurrency import UserNotifications

/// Decides where a tapped notification goes.
enum NotificationResponseRouting {
    /// The picker for the payment named by the notification. A notification without a valid UUID
    /// opens the Home screen. A UUID whose payment no longer exists is checked by `AppRouter`,
    /// which also opens the Home screen (requirement 9.5).
    static func route(userInfo: [AnyHashable: Any], identifier: String) -> AppRoute {
        guard let id = PendingNotificationPayload.expenseID(userInfo: userInfo, identifier: identifier) else {
            return .overview
        }
        return .categoryPicker(id)
    }

    /// Shown while the app is in the foreground: banner, list, sound and badge.
    static let foregroundPresentation: UNNotificationPresentationOptions = [.banner, .list, .sound, .badge]
}

/// Receives notification events from the system.
final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate, @unchecked Sendable {
    typealias Open = @Sendable (AppRoute) async -> Void
    private let open: Open

    /// Held for the life of the process, because the center keeps only a weak reference.
    private static let live = NotificationDelegate { route in
        await AppSession.shared.router.open(route)
    }

    init(open: @escaping Open) {
        self.open = open
    }

    /// Call once at launch, before the app finishes starting, so a response that launched the app
    /// is delivered.
    static func installLive() {
        UNUserNotificationCenter.current().delegate = live
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        NotificationResponseRouting.foregroundPresentation
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        // Only a tap on the notification itself opens something.
        guard response.actionIdentifier == UNNotificationDefaultActionIdentifier else { return }
        let request = response.notification.request
        let route = NotificationResponseRouting.route(userInfo: request.content.userInfo, identifier: request.identifier)
        await open(route)
    }
}
