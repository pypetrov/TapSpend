import ExpenseCore
import Foundation

/// Wraps the real repository so every change that affects a pending payment also updates its
/// notification and the badge. The change itself never fails because of a notification problem.
struct NotifyingRepository: ExpenseRepository {
    let base: any ExpenseRepository
    let notifications: NotificationClient
    let badge: PendingBadgeUpdater

    func capture(_ input: CapturedPaymentInput, at date: Date, defaultCurrency: CurrencyCode) async throws -> CaptureReceipt {
        let receipt = try await base.capture(input, at: date, defaultCurrency: defaultCurrency)
        await badge.sync()
        return receipt
    }

    func expense(id: UUID) async throws -> ExpenseSnapshot? { try await base.expense(id: id) }
    func query(_ query: ExpenseQuery) async throws -> [ExpenseSnapshot] { try await base.query(query) }
    func pending() async throws -> [ExpenseSnapshot] { try await base.pending() }
    func recent(limit: Int) async throws -> [ExpenseSnapshot] { try await base.recent(limit: limit) }

    func saveManual(_ draft: ExpenseDraft, at date: Date) async throws -> ExpenseSnapshot {
        // A manual expense always has a category, so it is never pending.
        try await base.saveManual(draft, at: date)
    }

    func update(_ draft: ExpenseDraft, at date: Date) async throws -> ExpenseSnapshot {
        let updated = try await base.update(draft, at: date)
        if updated.categoryID != nil { await notifications.removeNotification(for: updated.id) }
        await badge.sync()
        return updated
    }

    func assign(categoryID: UUID, to expenseID: UUID, at date: Date) async throws {
        try await base.assign(categoryID: categoryID, to: expenseID, at: date)
        await notifications.removeNotification(for: expenseID)
        await badge.sync()
    }

    func apply(_ edit: PendingPaymentEdit, to expenseID: UUID, at date: Date) async throws {
        // Neither edit changes whether the payment is pending, so the badge and notification stay as they are.
        try await base.apply(edit, to: expenseID, at: date)
    }
    func delete(id: UUID) async throws {
        try await base.delete(id: id)
        await notifications.removeNotification(for: id)
        await badge.sync()
    }

    func discard(id: UUID) async throws -> ExpenseSnapshot {
        let snapshot = try await base.discard(id: id)
        await notifications.removeNotification(for: id)
        await badge.sync()
        return snapshot
    }

    func restore(_ snapshot: ExpenseSnapshot) async throws {
        try await base.restore(snapshot)
        await badge.sync()
    }
}
