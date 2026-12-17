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
    private(set) var delivered: [String: LocalNotificationRequest] = [:]
    private(set) var removedDelivered: [String] = []
    private(set) var removedPending: [String] = []
    private(set) var badges: [Int] = []
    private(set) var addCount = 0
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
        delivered[request.identifier] = request
    }
    func removeDelivered(identifiers: [String]) async {
        removedDelivered += identifiers
        for id in identifiers { delivered[id] = nil }
    }
    func removePending(identifiers: [String]) async { removedPending += identifiers }
    func setBadgeCount(_ count: Int) async throws { badges.append(count) }

    /// The one notification currently delivered for `expenseID`, as the user would see it.
    func notification(for expenseID: UUID) -> LocalNotificationRequest? {
        delivered[PendingNotificationPayload.identifier(for: expenseID)]
    }
}
