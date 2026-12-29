import ExpenseCore
import Foundation
import Testing
@testable import TapSpend

/// Requirements 36.2, 36.8 to 36.11: a Backup_File of a real store restores exactly what was stored, and a restore
/// replaces the data, clears the pending notifications and the badge, or changes nothing when it fails.
@MainActor
@Suite("Backup and restore integration")
struct BackupRestoreIntegrationTests {
    private let codec = BackupCodec()

    /// Store content of every kind: captured payments on two cards (one with a merged alias), a custom and an
    /// archived category, a card quick set, a filed payment with a note and a pending one without an amount.
    private func fill(_ rig: CaptureRig) async throws {
        let categories = try #require(rig.dependencies.categories)
        let catalog = try #require(rig.dependencies.quickSets)
        let custom = try await categories.addCategory(name: "Backup Nt36 Café ☕", symbolName: "cup.and.saucer.fill",
                                                      colorToken: "brown", at: Date())
        let filed = try await rig.log(amount: "12.50", merchant: "Lidl, \"Sofia\"", cardName: "Debit Mastercard")
        _ = try await rig.log(amount: nil, merchant: "Shell", cardName: "Revolut Visa")
        let cards = try await catalog.cards()
        let ubb = try #require(cards.first(where: { $0.walletName == "Debit Mastercard" }))
        try await catalog.applyQuickSet(.add(categoryID: custom.id, to: .card(ubb.id)), at: Date())
        try await rig.repository.assign(categoryID: custom.id, to: filed.expense.id, at: Date())
        let all = try await categories.categories()
        let archived = try #require(all.first(where: { $0.builtInKey == "gifts" }))
        try await categories.archiveCategory(id: archived.id, at: Date())
        let stored = try #require(try await rig.repository.expense(id: filed.expense.id))
        _ = try await rig.repository.update(ExpenseDraft(
            id: stored.id, money: stored.money, merchant: stored.merchant, cardID: stored.cardID,
            categoryID: stored.categoryID, paymentDate: stored.paymentDate, note: "two\nlines 🎁"), at: Date())
    }

    @Test func aRestoredBackupHoldsExactlyTheStoredRecords() async throws {
        let rig = try await CaptureRig.make(foreground: .unavailable)
        defer { rig.destroy() }
        let destructive = try #require(rig.dependencies.destructive)
        try await fill(rig)
        let before = try await destructive.snapshotAll(at: Date(), appVersion: "test")
        let data = try codec.encode(before)
        // Changes after the backup: a new payment and a reset category list.
        _ = try await rig.log(amount: "99.00", merchant: "After backup")
        _ = try await destructive.resetAllData()

        let document = try codec.decodeAndValidate(data).get()
        try await destructive.restore(document)
        let after = try await destructive.snapshotAll(at: before.createdAt, appVersion: "test")
        #expect(after == before)
        #expect(after.expenses.count == 2 && after.cards.count == 2)
        // Sub-millisecond capture times came back unchanged (36.11).
        #expect(after.expenses.map(\.paymentDate) == before.expenses.map(\.paymentDate))
    }

    @Test func aRestoreClearsPendingNotificationsAndSetsTheBadgeFromTheFile() async throws {
        let rig = try await CaptureRig.make(foreground: .unavailable)
        defer { rig.destroy() }
        let destructive = try #require(rig.dependencies.destructive)
        let kept = try await rig.log(amount: "1.00", merchant: "In the backup")
        let data = try codec.encode(try await destructive.snapshotAll(at: Date(), appVersion: "test"))
        let later = try await rig.log(amount: "2.00", merchant: "Not in the backup")
        #expect(await rig.notification(for: later.expense) != nil)

        try await destructive.restore(try codec.decodeAndValidate(data).get())
        #expect(await rig.notification(for: later.expense) == nil)
        #expect(await rig.notification(for: kept.expense) == nil)
        // One pending payment in the file.
        #expect(await rig.center.badges.last == 1)
        let pending = try await rig.pending().map(\.id)
        #expect(pending == [kept.expense.id])
    }

    @Test func aFailedRestoreChangesNothing() async throws {
        let rig = try await CaptureRig.make(foreground: .unavailable)
        defer { rig.destroy() }
        let destructive = try #require(rig.dependencies.destructive)
        try await fill(rig)
        let before = try await destructive.snapshotAll(at: Date(), appVersion: "test")
        // On a card the store already has: a new card would stay after the payment is deleted.
        let other = try await rig.log(amount: "7.00", merchant: "Only in the file", cardName: "Revolut Visa")
        let file = try await destructive.snapshotAll(at: Date(), appVersion: "test")
        let current = try await destructive.snapshotAll(at: before.createdAt, appVersion: "test")
        try await rig.repository.delete(id: other.expense.id)
        let badges = await rig.center.badges
        // The save is refused, so the deletes and inserts staged before it are discarded with it (36.10).
        rig.setStoreReadOnly(true)
        await #expect(throws: (any Error).self) { try await destructive.restore(file) }
        rig.setStoreReadOnly(false)
        let after = try await destructive.snapshotAll(at: before.createdAt, appVersion: "test")
        #expect(after == before && after != current)
        // No side effect ran: the badge was not recomputed.
        #expect(await rig.center.badges == badges)
    }
}
