import Foundation
@preconcurrency import UserNotifications

/// A local notification, described without UserNotifications types so tests can use a fake center.
struct LocalNotificationRequest: Sendable, Equatable {
    let identifier: String
    let title: String
    let body: String
    /// Only the expense UUID (see `PendingNotificationPayload`).
    let userInfo: [String: String]
    /// When to show it. Nil shows it at once.
    var fireDate: Date?
    /// The registered `NotificationActionCategory` whose buttons it shows, or nil for none.
    var categoryIdentifier: String?
    init(identifier: String, title: String, body: String, userInfo: [String: String], fireDate: Date? = nil,
         categoryIdentifier: String? = nil) {
        self.identifier = identifier
        self.title = title
        self.body = body
        self.userInfo = userInfo
        self.fireDate = fireDate
        self.categoryIdentifier = categoryIdentifier
    }
}

/// A notification category and its buttons, described without UserNotifications types (requirement 35).
struct NotificationActionCategory: Sendable, Equatable {
    struct Action: Sendable, Equatable {
        let identifier: String
        let title: String
        /// Brings the app to the foreground (Choose). Category buttons run in the background.
        let opensApp: Bool
    }
    let identifier: String
    let actions: [Action]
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
    /// Adds the request, to show at its `fireDate` or at once. A request with an identifier that is
    /// already pending or delivered replaces it.
    func add(_ request: LocalNotificationRequest) async throws
    func removeDelivered(identifiers: [String]) async
    func removePending(identifiers: [String]) async
    /// The identifiers of every notification still waiting for its date.
    func pendingIdentifiers() async -> [String]
    /// The identifiers of every notification that is shown in Notification Center.
    func deliveredIdentifiers() async -> [String]
    func setBadgeCount(_ count: Int) async throws
    /// The notification categories registered with the system.
    func registeredCategories() async -> [NotificationActionCategory]
    /// Replaces the registered notification categories.
    func setCategories(_ categories: [NotificationActionCategory]) async
    /// The categories that notifications still shown or waiting refer to.
    func categoryIdentifiersInUse() async -> Set<String>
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
    /// Bounded like the other system calls: a center that never answers must not hold up the caller.
    /// A late answer is dropped, and a request the system did not confirm in time counts as added.
    func add(_ request: LocalNotificationRequest) async throws {
        let content = UNMutableNotificationContent()
        content.title = request.title
        content.body = request.body
        content.sound = .default
        content.userInfo = request.userInfo
        if let category = request.categoryIdentifier { content.categoryIdentifier = category }
        let unRequest = UNNotificationRequest(identifier: request.identifier, content: content, trigger: Self.trigger(for: request.fireDate))
        let outcome = await answer(within: Self.systemCallTimeout, fallback: Result<Void, any Error>.success(())) {
            do {
                try await UNUserNotificationCenter.current().add(unRequest)
                return .success(())
            } catch {
                return .failure(error)
            }
        }
        try outcome.get()
    }

    /// No trigger delivers at once; a date in the past is delivered after the shortest delay the system allows.
    private static func trigger(for fireDate: Date?) -> UNNotificationTrigger? {
        guard let fireDate else { return nil }
        return UNTimeIntervalNotificationTrigger(timeInterval: max(1, fireDate.timeIntervalSinceNow), repeats: false)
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
    func pendingIdentifiers() async -> [String] {
        await answer(within: Self.systemCallTimeout, fallback: [String]()) {
            await UNUserNotificationCenter.current().pendingNotificationRequests().map(\.identifier)
        }
    }
    func deliveredIdentifiers() async -> [String] {
        await answer(within: Self.systemCallTimeout, fallback: [String]()) {
            await UNUserNotificationCenter.current().deliveredNotifications().map(\.request.identifier)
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

    func registeredCategories() async -> [NotificationActionCategory] {
        await answer(within: Self.systemCallTimeout, fallback: [NotificationActionCategory]()) {
            await UNUserNotificationCenter.current().notificationCategories().map { category in
                NotificationActionCategory(identifier: category.identifier, actions: category.actions.map {
                    NotificationActionCategory.Action(
                        identifier: $0.identifier, title: $0.title, opensApp: $0.options.contains(.foreground))
                })
            }
        }
    }

    /// The system types are built inside the bounded call, so only Sendable values cross into it.
    func setCategories(_ categories: [NotificationActionCategory]) async {
        await answer(within: Self.systemCallTimeout, fallback: ()) {
            let system = categories.map { category in
                UNNotificationCategory(
                    identifier: category.identifier,
                    actions: category.actions.map {
                        UNNotificationAction(identifier: $0.identifier, title: $0.title, options: $0.opensApp ? [.foreground] : [])
                    },
                    intentIdentifiers: [], options: [])
            }
            UNUserNotificationCenter.current().setNotificationCategories(Set(system))
        }
    }

    func categoryIdentifiersInUse() async -> Set<String> {
        await answer(within: Self.systemCallTimeout, fallback: Set<String>()) {
            let waiting = await UNUserNotificationCenter.current().pendingNotificationRequests().map(\.content.categoryIdentifier)
            let shown = await UNUserNotificationCenter.current().deliveredNotifications().map(\.request.content.categoryIdentifier)
            return Set(waiting + shown)
        }
    }
}
