import ExpenseCore
import Foundation
@testable import TapSpend

/// A deliberate failure for tests; carries no meaning beyond "something went wrong".
struct TestFailure: Error, Equatable {}

/// A notification center that records what the app asks of it. Like the real one, adding a request
/// with an existing identifier replaces the old request.
actor FakeNotificationCenter: NotificationCentering {
    var current: NotificationPermission
    var grantsOnRequest = true
    var addFails = false
    private(set) var requestedAuthorization = 0
    /// Shown already, by identifier.
    private(set) var delivered: [String: LocalNotificationRequest] = [:]
    /// Waiting for their `fireDate`, by identifier.
    private(set) var pending: [String: LocalNotificationRequest] = [:]
    private(set) var removedDelivered: [String] = []
    private(set) var removedPending: [String] = []
    private(set) var badges: [Int] = []
    private(set) var addCount = 0
    /// The registered notification categories, as last set.
    private(set) var categories: [NotificationActionCategory] = []
    private(set) var setCategoriesCount = 0
    private var addObserver: (@Sendable (LocalNotificationRequest) async -> Void)?

    init(_ permission: NotificationPermission = .allowedWithBadge) { current = permission }

    func setGrantsOnRequest(_ value: Bool) { grantsOnRequest = value }
    func setAddFails(_ value: Bool) { addFails = value }
    func setPermission(_ value: NotificationPermission) { current = value }
    /// Called with every request just before it is stored, to check what the app had done by then.
    func observeAdds(_ observer: @escaping @Sendable (LocalNotificationRequest) async -> Void) { addObserver = observer }

    func requestAuthorization() async throws -> Bool {
        requestedAuthorization += 1
        return grantsOnRequest
    }
    func permission() async -> NotificationPermission { current }
    func add(_ request: LocalNotificationRequest) async throws {
        addCount += 1
        await addObserver?(request)
        if addFails { throw TestFailure() }
        // Like the real center, a new request replaces the old one with its identifier, shown or waiting.
        delivered[request.identifier] = nil
        pending[request.identifier] = nil
        if request.fireDate == nil {
            delivered[request.identifier] = request
        } else {
            pending[request.identifier] = request
        }
    }
    func removeDelivered(identifiers: [String]) async {
        removedDelivered += identifiers
        for id in identifiers { delivered[id] = nil }
    }
    func removePending(identifiers: [String]) async {
        removedPending += identifiers
        for id in identifiers { pending[id] = nil }
    }
    func pendingIdentifiers() async -> [String] { Array(pending.keys) }
    func deliveredIdentifiers() async -> [String] { Array(delivered.keys) }
    func setBadgeCount(_ count: Int) async throws { badges.append(count) }
    func registeredCategories() async -> [NotificationActionCategory] { categories }
    func setCategories(_ categories: [NotificationActionCategory]) async {
        setCategoriesCount += 1
        self.categories = categories
    }
    func categoryIdentifiersInUse() async -> Set<String> {
        Set((Array(delivered.values) + Array(pending.values)).compactMap(\.categoryIdentifier))
    }
    /// The buttons a notification shows: its registered category's actions.
    func actions(of request: LocalNotificationRequest) -> [NotificationActionCategory.Action] {
        categories.first { $0.identifier == request.categoryIdentifier }?.actions ?? []
    }

    /// The one notification currently delivered for `expenseID`, as the user would see it.
    func notification(for expenseID: UUID) -> LocalNotificationRequest? {
        delivered[PendingNotificationPayload.identifier(for: expenseID)]
    }
}
