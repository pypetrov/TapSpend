import Foundation
@preconcurrency import UserNotifications

/// A local notification, described without UserNotifications types so tests can use a fake center.
struct LocalNotificationRequest: Sendable, Equatable {
    let identifier: String
    let title: String
    let body: String
    /// Only the expense UUID (see `PendingNotificationPayload`).
    let userInfo: [String: String]
}

/// What the user allowed in Settings.
struct NotificationPermission: Sendable, Equatable {
    enum Status: Sendable, Equatable { case notDetermined, denied, allowed }
    var status: Status
    var canBadge: Bool

    static let notDetermined = NotificationPermission(status: .notDetermined, canBadge: false)
    static let denied = NotificationPermission(status: .denied, canBadge: false)
    static let allowedWithBadge = NotificationPermission(status: .allowed, canBadge: true)

    var isAllowed: Bool { status == .allowed }
}

/// The part of `UNUserNotificationCenter` TapSpend uses. The real one is `SystemNotificationCenter`.
protocol NotificationCentering: Sendable {
    /// Asks for alerts, sounds and badges. Returns whether the user granted permission.
    func requestAuthorization() async throws -> Bool
    func permission() async -> NotificationPermission
    /// Adds the request. A request with an identifier that is already pending or delivered replaces it.
    func add(_ request: LocalNotificationRequest) async throws
    func removeDelivered(identifiers: [String]) async
    func removePending(identifiers: [String]) async
    func setBadgeCount(_ count: Int) async throws
}

/// The real notification center.
struct SystemNotificationCenter: NotificationCentering {
    /// The options requested during onboarding (requirement 1.4).
    static let authorizationOptions: UNAuthorizationOptions = [.alert, .sound, .badge]

    func requestAuthorization() async throws -> Bool {
        try await UNUserNotificationCenter.current().requestAuthorization(options: Self.authorizationOptions)
    }

    /// How long to wait for the system before moving on: a permission lookup then counts as "not
    /// allowed", and a badge update that has not answered is left to the system.
    static let systemCallTimeout = Duration.seconds(2)
    func permission() async -> NotificationPermission {
        await answer(within: Self.systemCallTimeout, fallback: NotificationPermission.denied) {
            let settings = await UNUserNotificationCenter.current().notificationSettings()
            switch settings.authorizationStatus {
            case .notDetermined:
                return .notDetermined
            case .denied:
                return .denied
            case .authorized, .provisional, .ephemeral:
                return NotificationPermission(status: .allowed, canBadge: settings.badgeSetting == .enabled)
            @unknown default:
                return .denied
            }
        }
    }
    func add(_ request: LocalNotificationRequest) async throws {
        let content = UNMutableNotificationContent()
        content.title = request.title
        content.body = request.body
        content.sound = .default
        content.userInfo = request.userInfo
        // No trigger: delivered immediately.
        let unRequest = UNNotificationRequest(identifier: request.identifier, content: content, trigger: nil)
        try await UNUserNotificationCenter.current().add(unRequest)
    }

    /// Bounded like every system call here (see `answer`): where the notification daemon does not
    /// answer, these calls have been seen not to return, and filing a payment waits for them.
    func removeDelivered(identifiers: [String]) async {
        await answer(within: Self.systemCallTimeout, fallback: ()) {
            UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: identifiers)
        }
    }
    func removePending(identifiers: [String]) async {
        await answer(within: Self.systemCallTimeout, fallback: ()) {
            UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: identifiers)
        }
    }
    /// Bounded like the other system calls: the badge is a side effect of filing a payment, and a
    /// center that never answers must not hold up the picker closing. A late answer is dropped.
    func setBadgeCount(_ count: Int) async throws {
        let outcome = await answer(within: Self.systemCallTimeout, fallback: Result<Void, any Error>.success(())) {
            do {
                try await UNUserNotificationCenter.current().setBadgeCount(count)
                return .success(())
            } catch {
                return .failure(error)
            }
        }
        try outcome.get()
    }
}
