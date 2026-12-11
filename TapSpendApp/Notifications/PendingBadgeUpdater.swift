import ExpenseCore
import Foundation

/// Keeps the app icon badge equal to the number of pending payments (requirement 11.4).
/// Updates run one after another, so an older count can never overwrite a newer one.
actor PendingBadgeUpdater {
    typealias PendingCount = @Sendable () async throws -> Int

    private let center: any NotificationCentering
    private let pendingCount: PendingCount
    private var tail: Task<Void, Never>?

    init(center: any NotificationCentering, pendingCount: @escaping PendingCount) {
        self.center = center
        self.pendingCount = pendingCount
    }

    /// Reads the pending count and shows it. Does nothing when the user did not allow badges;
    /// nothing here can fail the change that triggered it.
    func sync() async {
        let previous = tail
        let task = Task { [self] in
            await previous?.value
            await apply()
        }
        tail = task
        await task.value
    }

    private func apply() async {
        let permission = await center.permission()
        guard permission.isAllowed, permission.canBadge else { return }
        guard let count = try? await pendingCount() else { return }
        try? await center.setBadgeCount(PendingBadge.value(forPendingCount: count))
    }
}
