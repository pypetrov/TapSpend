import ExpenseCore
import Foundation

/// What one destructive command removed, so the side effects (notifications, badge, filters) can
/// follow the commit without reading the store again (requirement 25).
struct DestructiveReceipt: Sendable, Equatable {
    var removedExpenseIDs: Set<UUID> = []
    /// The removed payments that had no category yet; their notifications must go too (25.14).
    var removedPendingIDs: Set<UUID> = []
    var removedCardIDs: Set<UUID> = []
    var removedCategoryIDs: Set<UUID> = []
    var removedBudgetIDs: Set<UUID> = []
    /// True for Reset all data, which also clears every pending-payment and budget notification (25.17).
    var isReset = false

    /// The number of payments removed, for the confirmation and the result message.
    var removedExpenseCount: Int { removedExpenseIDs.count }
}

/// The administrative delete and reset commands (requirement 25). Each one is a single
/// transaction: a failed save leaves every record unchanged and throws (25.18).
protocol DataManaging: Sendable {
    /// How many payments have a payment date in the half-open interval, for the confirmation (25.4, 25.13).
    func countExpenses(in interval: DateInterval) async throws -> Int
    /// Removes exactly the payments with these ids. Ids that no longer exist are ignored (25.3).
    func deleteExpenses(ids: Set<UUID>) async throws -> DestructiveReceipt
    /// Removes exactly the payments dated in `[start, end)` (25.4).
    func deleteExpenses(in interval: DateInterval) async throws -> DestructiveReceipt
    /// Deletes a card with its Wallet names and quick set. Its payments stay, without a card (25.6, 25.7).
    func deleteCard(id: UUID, at date: Date) async throws -> DestructiveReceipt
    /// Deletes every payment, card, quick set and custom category, then restores the built-in
    /// categories and the default quick set. Preferences are not touched (25.8 to 25.11).
    func resetAllData(at date: Date) async throws -> DestructiveReceipt
    /// Every record, read in one context, as a Backup_File's content (36.2).
    func snapshotAll(at date: Date, appVersion: String) async throws -> BackupDocument
    /// Replaces every payment, card, alias, quick set and category with the document's, in one transaction, and
    /// keeps the preferences (36.8). The document must come from `BackupCodec.decodeAndValidate`.
    func restore(_ document: BackupDocument, at date: Date) async throws -> DestructiveReceipt
}
