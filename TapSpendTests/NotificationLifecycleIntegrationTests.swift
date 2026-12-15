import ExpenseCore
import Foundation
import Testing
@testable import TapSpend

/// How a pending payment can leave the pending list.
enum Resolution: CaseIterable, Sendable {
    case assign, discard, delete

    /// Assigning keeps the payment, so its picker can still open; the other two remove it.
    var removesThePayment: Bool { self != .assign }

    @MainActor
    func apply(to expense: ExpenseSnapshot, in rig: CaptureRig) async throws {
        switch self {
        case .assign: try await rig.repository.assign(categoryID: rig.someCategoryID, to: expense.id, at: expense.paymentDate)
        case .discard: _ = try await rig.repository.discard(id: expense.id)
        case .delete: try await rig.repository.delete(id: expense.id)
        }
    }
}

/// Notifications, the badge and routing after a payment was captured by the real intent.
@MainActor
@Suite("Notification lifecycle integration")
struct NotificationLifecycleIntegrationTests {
    @Test func tappingTheFallbackNotificationOpensThatPaymentsPicker() async throws {
        let rig = try await CaptureRig.make(foreground: .unavailable)
        defer { rig.destroy() }
        let payment = try await rig.log()
        let notification = try #require(await rig.notification(for: payment.expense))
        rig.router.dismiss()

        await rig.tap(notification)
        #expect(rig.router.presented == .categoryPicker(payment.expense.id))
    }

    @Test(arguments: Resolution.allCases)
    func resolvingAPaymentRemovesItsNotificationAndLowersTheBadge(resolution: Resolution) async throws {
        let rig = try await CaptureRig.make(foreground: .unavailable)
        defer { rig.destroy() }
        let payment = try await rig.log()
        try await resolution.apply(to: payment.expense, in: rig)

        #expect(await rig.notification(for: payment.expense) == nil)
        #expect(await rig.center.badges == [1, 0])
    }

    @Test(arguments: Resolution.allCases.filter(\.removesThePayment))
    func tappingANotificationForARemovedPaymentOpensHome(resolution: Resolution) async throws {
        let rig = try await CaptureRig.make(foreground: .unavailable)
        defer { rig.destroy() }
        let payment = try await rig.log()
        let seenByTheUser = try #require(await rig.notification(for: payment.expense))
        try await resolution.apply(to: payment.expense, in: rig)

        await rig.tap(seenByTheUser)
        #expect(rig.router.presented == nil)
    }

    @Test func tappingANotificationForAnUnknownPaymentOpensHome() async throws {
        let rig = try await CaptureRig.make()
        defer { rig.destroy() }
        let unknown = UUID()
        await rig.tap(LocalNotificationRequest(
            identifier: PendingNotificationPayload.identifier(for: unknown), title: "", body: "",
            userInfo: PendingNotificationPayload.userInfo(for: unknown)))
        #expect(rig.router.presented == nil)
    }

    @Test func resolvingOnePaymentLeavesTheOthersNotificationAlone() async throws {
        let rig = try await CaptureRig.make(foreground: .unavailable)
        defer { rig.destroy() }
        let kept = try await rig.log(amount: "1.00")
        let resolved = try await rig.log(amount: "2.00")
        try await Resolution.assign.apply(to: resolved.expense, in: rig)

        #expect(await rig.notification(for: kept.expense) != nil)
        #expect(await rig.notification(for: resolved.expense) == nil)
    }

    @Test func badgeFollowsThePendingCountAcrossCapturesAndResolutions() async throws {
        let rig = try await CaptureRig.make(foreground: .unavailable)
        defer { rig.destroy() }
        let first = try await rig.log(amount: "1.00")
        let second = try await rig.log(amount: "2.00")
        _ = try await rig.log(amount: "3.00")
        try await Resolution.assign.apply(to: first.expense, in: rig)
        try await Resolution.discard.apply(to: second.expense, in: rig)

        #expect(await rig.center.badges == [1, 2, 3, 2, 1])
    }

    @Test func badgeCatchesUpWhenPermissionIsGrantedAndTheAppBecomesActive() async throws {
        let rig = try await CaptureRig.make(permission: .denied, foreground: .unavailable)
        defer { rig.destroy() }
        _ = try await rig.log()
        _ = try await rig.log(amount: "2.00")
        #expect(await rig.center.badges.isEmpty)

        await rig.center.setPermission(.allowedWithBadge)
        await rig.session.sceneBecameActive()
        #expect(await rig.center.badges == [2])
    }
}
