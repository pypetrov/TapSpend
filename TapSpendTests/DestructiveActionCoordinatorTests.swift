import ExpenseCore
import Foundation
import Testing
@testable import TapSpend

/// Requirements 25.14, 25.15, 25.17 and 25.18: what follows a destructive command, with an injected
/// notification center and the real capture path.
@MainActor
@Suite("Destructive action coordinator")
struct DestructiveActionCoordinatorTests {
    private func withRig(_ body: (CaptureRig, DestructiveActionCoordinator) async throws -> Void) async throws {
        // `.unavailable` makes every capture post its fallback notification.
        let rig = try await CaptureRig.make(foreground: .unavailable)
        defer { rig.destroy() }
        let coordinator = try #require(rig.dependencies.destructive)
        try await body(rig, coordinator)
    }

    private func post(_ identifier: String, at fireDate: Date? = nil, in rig: CaptureRig) async throws {
        try await rig.center.add(LocalNotificationRequest(
            identifier: identifier, title: "t", body: "b", userInfo: [:], fireDate: fireDate))
    }

    @Test func deletingPaymentsRemovesTheirNotificationsAndLowersTheBadge() async throws {
        try await withRig { rig, coordinator in
            let first = try await rig.log(merchant: "A").expense
            let second = try await rig.log(merchant: "B").expense
            let third = try await rig.log(merchant: "C").expense
            let receipt = try await coordinator.deleteExpenses(ids: [first.id, second.id])
            #expect(receipt.removedPendingIDs == [first.id, second.id])
            #expect(await rig.notification(for: first) == nil)
            #expect(await rig.notification(for: second) == nil)
            #expect(await rig.notification(for: third) != nil)
            #expect(await rig.center.badges.last == 1)
        }
    }

    @Test func deletingAFiledPaymentLeavesTheOtherNotificationsAndKeepsTheBadge() async throws {
        try await withRig { rig, coordinator in
            let pending = try await rig.log(merchant: "A").expense
            let filed = try await rig.log(merchant: "B").expense
            try await rig.repository.assign(categoryID: rig.someCategoryID, to: filed.id, at: Date())
            let receipt = try await coordinator.deleteExpenses(ids: [filed.id])
            #expect(receipt.removedPendingIDs.isEmpty)
            #expect(await rig.notification(for: pending) != nil)
            #expect(await rig.center.badges.last == 1)
        }
    }

    @Test func resetClearsEveryPendingAndBudgetNotificationButKeepsTheSigningReminder() async throws {
        try await withRig { rig, coordinator in
            let payment = try await rig.log().expense
            try await post("pending.\(UUID().uuidString)", at: Date().addingTimeInterval(3_600), in: rig)
            try await post("budget.\(UUID().uuidString)", in: rig)
            try await post("budget.\(UUID().uuidString)", at: Date().addingTimeInterval(3_600), in: rig)
            try await post("signing-expiry", at: Date().addingTimeInterval(3_600), in: rig)
            try await post("signing-expiry-shown", in: rig)
            _ = try await coordinator.resetAllData(at: Date())
            let identifiers = Set(await rig.center.pendingIdentifiers() + rig.center.deliveredIdentifiers())
            #expect(identifiers == ["signing-expiry", "signing-expiry-shown"])
            #expect(await rig.notification(for: payment) == nil)
            #expect(await rig.center.badges.last == 0)
            let remaining = try await rig.pending()
            #expect(remaining.isEmpty)
        }
    }

    @Test func aFailedCommandChangesNothingAndRunsNoSideEffect() async throws {
        try await withRig { rig, coordinator in
            let payment = try await rig.log().expense
            let badgesBefore = await rig.center.badges
            let removedBefore = await rig.center.removedDelivered
            await #expect(throws: RepositoryError.notFound) { try await coordinator.deleteCard(id: UUID()) }
            #expect(await rig.notification(for: payment) != nil)
            #expect(await rig.center.badges == badgesBefore)
            #expect(await rig.center.removedDelivered == removedBefore)
            let remaining = try await rig.pending()
            #expect(remaining.count == 1)
        }
    }

    @Test func deletingACardKeepsItsPaymentsAndTheirNotifications() async throws {
        try await withRig { rig, coordinator in
            let payment = try await rig.log(cardName: "UBB Visa").expense
            let cardID = try #require(payment.cardID)
            let receipt = try await coordinator.deleteCard(id: cardID)
            #expect(receipt.removedCardIDs == [cardID])
            #expect(await rig.notification(for: payment) != nil)
            let stored = try #require(try await rig.repository.expense(id: payment.id))
            #expect(stored.cardID == nil)
        }
    }

    @Test func noPermissionMeansNoBadgeChange() async throws {
        try await withRig { rig, coordinator in
            let payment = try await rig.log().expense
            await rig.center.setPermission(.denied)
            let badgesBefore = await rig.center.badges
            try await coordinator.deleteExpenses(ids: [payment.id])
            #expect(await rig.center.badges == badgesBefore)
        }
    }
}
