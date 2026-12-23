import Foundation

/// Runs a destructive command, then, only after it committed, brings everything that mirrors the
/// store in line: the notifications of the removed payments and the badge (requirements 25.14,
/// 25.15 and 25.17). A command that throws has changed nothing, so no side effect runs.
///
/// Filters that point at a removed card or category go back to "all" by themselves: the filter model
/// follows the store and drops a selection that no longer exists (requirement 25.16). The screen that
/// called the command also tells the session that the data changed.
struct DestructiveActionCoordinator: Sendable {
    let data: any DataManaging
    let notifications: NotificationClient
    let badge: PendingBadgeUpdater

    func countExpenses(in interval: DateInterval) async throws -> Int {
        try await data.countExpenses(in: interval)
    }

    @discardableResult
    func deleteExpenses(ids: Set<UUID>) async throws -> DestructiveReceipt {
        await finish(try await data.deleteExpenses(ids: ids))
    }

    @discardableResult
    func deleteExpenses(in interval: DateInterval) async throws -> DestructiveReceipt {
        await finish(try await data.deleteExpenses(in: interval))
    }

    @discardableResult
    func deleteCard(id: UUID, at date: Date = Date()) async throws -> DestructiveReceipt {
        await finish(try await data.deleteCard(id: id, at: date))
    }

    @discardableResult
    func resetAllData(at date: Date = Date()) async throws -> DestructiveReceipt {
        await finish(try await data.resetAllData(at: date))
    }

    /// The side effects, in a fixed order: notifications, then the badge from the remaining pending count.
    private func finish(_ receipt: DestructiveReceipt) async -> DestructiveReceipt {
        if receipt.isReset {
            await notifications.removeAllPendingPaymentAndBudgetNotifications()
        } else {
            await notifications.removeNotifications(for: receipt.removedPendingIDs)
        }
        await badge.sync()
        return receipt
    }
}
