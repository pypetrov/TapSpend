import ExpenseCore
import Foundation
import Testing
@testable import TapSpend

/// How the system can answer a request to continue in the foreground and fail.
enum ContinuationFailure: CaseIterable, Sendable {
    case deniedByUser, systemError

    var error: any Error {
        switch self {
        case .deniedByUser: CancellationError()
        case .systemError: TestFailure()
        }
    }
}

/// `LogApplePayPaymentIntent().perform()` over the real coordinator, router, store, notification
/// client and badge. Only the foreground state and the notification center are scripted.
@MainActor
@Suite("Capture path integration")
struct CapturePathIntegrationTests {
    @Test func alreadyForegroundStoresShowsThePickerAndReturnsTheDialog() async throws {
        let rig = try await CaptureRig.make(foreground: .active)
        defer { rig.destroy() }
        let payment = try await rig.log(walletLabel: "Groceries")

        #expect(payment.dialog.contains("Lidl"))
        #expect(payment.expense.merchant == "Lidl")
        #expect(payment.expense.walletLabel == "Groceries")
        #expect(payment.expense.source == .automated)
        #expect(payment.expense.categoryID == nil)
        #expect(rig.router.presented == .categoryPicker(payment.expense.id))
        #expect(rig.continuationRequests == 0)
        #expect(await rig.center.addCount == 0)
        #expect(await rig.center.badges == [1])
    }

    @Test func continuationIsRequestedOnlyAfterThePaymentIsStoredAndTheRouteQueued() async throws {
        let rig = try await CaptureRig.make(foreground: .canContinue)
        defer { rig.destroy() }
        let payment = try await rig.log()

        #expect(rig.continuationRequests == 1)
        #expect(rig.momentAtContinuation == StoreMoment(pendingCount: 1, presented: .categoryPicker(payment.expense.id)))
        #expect(await rig.center.addCount == 0)
    }

    @Test(arguments: ContinuationFailure.allCases)
    func failedContinuationFallsBackToANotificationForTheSamePayment(failure: ContinuationFailure) async throws {
        let rig = try await CaptureRig.make(foreground: .canContinue)
        defer { rig.destroy() }
        rig.continuation = .failure(failure.error)
        let payment = try await rig.log()

        #expect(rig.continuationRequests == 1)
        let notification = try #require(await rig.notification(for: payment.expense))
        #expect(notification.body.contains("Lidl") && notification.body.contains("UBB Visa"))
        #expect(notification.userInfo == PendingNotificationPayload.userInfo(for: payment.expense.id))
        #expect(try await rig.pending().map(\.id) == [payment.expense.id])
        #expect(payment.dialog.contains("Lidl"))
    }

    @Test func notificationIsPostedOnlyAfterThePaymentIsStored() async throws {
        let rig = try await CaptureRig.make(foreground: .unavailable)
        defer { rig.destroy() }
        let payment = try await rig.log()

        #expect(rig.continuationRequests == 0)
        #expect(rig.momentAtNotification == StoreMoment(pendingCount: 1, presented: .categoryPicker(payment.expense.id)))
    }

    @Test func deniedNotificationPermissionStillKeepsThePaymentPending() async throws {
        let rig = try await CaptureRig.make(permission: .denied, foreground: .unavailable)
        defer { rig.destroy() }
        let payment = try await rig.log()

        #expect(try await rig.pending().map(\.id) == [payment.expense.id])
        #expect(payment.dialog.contains("Lidl"))
        #expect(await rig.center.addCount == 0)
        #expect(await rig.center.badges.isEmpty)
    }

    @Test func aNotificationThatCannotBePostedDoesNotLoseThePayment() async throws {
        let rig = try await CaptureRig.make(foreground: .unavailable)
        defer { rig.destroy() }
        await rig.center.setAddFails(true)
        let payment = try await rig.log()

        #expect(try await rig.pending().map(\.id) == [payment.expense.id])
        #expect(await rig.center.delivered.isEmpty)
    }

    @Test func aPaymentCapturedBeforeTheSceneIsReadyIsPresentedWhenItAppears() async throws {
        let rig = try await CaptureRig.make(foreground: .unavailable, sceneReady: false)
        defer { rig.destroy() }
        let payment = try await rig.log()
        #expect(rig.router.bufferedRoute == .categoryPicker(payment.expense.id))
        #expect(rig.router.presented == nil)

        await rig.router.sceneDidBecomeReady()
        #expect(rig.router.presented == .categoryPicker(payment.expense.id))
    }

    @Test func eachPaymentGetsItsOwnNotification() async throws {
        let rig = try await CaptureRig.make(foreground: .unavailable)
        defer { rig.destroy() }
        let first = try await rig.log(amount: "1.00")
        let second = try await rig.log(amount: "2.00")

        #expect(await rig.notification(for: first.expense) != nil)
        #expect(await rig.notification(for: second.expense) != nil)
        #expect(await rig.center.delivered.count == 2)
    }
}
