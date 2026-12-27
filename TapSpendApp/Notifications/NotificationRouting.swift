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

    enum Action: Equatable {
        /// A category button: file the payment in the background.
        case assign(UUID)
        /// A tap on the notification or Choose: open the picker (9.4, 35.4).
        case open
        /// Dismissing, or anything else.
        case ignore
    }
    static func action(_ identifier: String) -> Action {
        if let categoryID = NotificationActionID.assignedCategory(in: identifier) { return .assign(categoryID) }
        if identifier == UNNotificationDefaultActionIdentifier || identifier == NotificationActionID.choose { return .open }
        return .ignore
    }
    /// Shown while the app is in the foreground: banner, list, sound and badge.
    static let foregroundPresentation: UNNotificationPresentationOptions = [.banner, .list, .sound, .badge]
}

/// Receives notification events from the system.
final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate, @unchecked Sendable {
    typealias Open = @Sendable (AppRoute) async -> Void
    /// Files the payment (the first UUID) under the category (the second) from a category button.
    typealias Assign = @Sendable (_ expenseID: UUID, _ categoryID: UUID) async -> Void
    private let open: Open
    private let assign: Assign
    /// Held for the life of the process, because the center keeps only a weak reference.
    private static let live = NotificationDelegate(
        open: { route in await AppSession.shared.router.open(route) },
        assign: { expenseID, categoryID in
            guard let handler = await AppSession.shared.notificationActionHandler() else { return }
            await answer(within: NotificationActionHandler.timeLimit, fallback: ()) {
                await handler.handle(categoryID: categoryID, expenseID: expenseID)
            }
        })
    init(open: @escaping Open, assign: @escaping Assign = { _, _ in }) {
        self.open = open
        self.assign = assign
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
        let request = response.notification.request
        switch NotificationResponseRouting.action(response.actionIdentifier) {
        case .assign(let categoryID):
            // In the background: the app is not brought forward (35.5).
            guard let expenseID = PendingNotificationPayload.expenseID(
                userInfo: request.content.userInfo, identifier: request.identifier) else { return }
            await assign(expenseID, categoryID)
        case .open:
            await open(NotificationResponseRouting.route(userInfo: request.content.userInfo, identifier: request.identifier))
        case .ignore:
            return
        }
    }
}
