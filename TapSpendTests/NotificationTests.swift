import ExpenseCore
import Foundation
import Testing
@preconcurrency import UserNotifications
@testable import TapSpend

private struct Boom: Error {}

/// A notification center that records what the app asks of it. Like the real one, adding a request
/// with an existing identifier replaces the old request.
private actor FakeCenter: NotificationCentering {
    var current: NotificationPermission
    var grantsOnRequest = true
    var addFails = false
    private(set) var requestedAuthorization = 0
    private(set) var delivered: [String: LocalNotificationRequest] = [:]
    private(set) var removedDelivered: [String] = []
    private(set) var removedPending: [String] = []
    private(set) var badges: [Int] = []
    private(set) var addCount = 0

    init(_ permission: NotificationPermission = .allowedWithBadge) { current = permission }

    func setAddFails(_ value: Bool) { addFails = value }
    func setPermission(_ value: NotificationPermission) { current = value }

    func requestAuthorization() async throws -> Bool {
        requestedAuthorization += 1
        return grantsOnRequest
    }
    func permission() async -> NotificationPermission { current }
    func add(_ request: LocalNotificationRequest) async throws {
        addCount += 1
        if addFails { throw Boom() }
        delivered[request.identifier] = request
    }
    func removeDelivered(identifiers: [String]) async {
        removedDelivered += identifiers
        for id in identifiers { delivered[id] = nil }
    }
    func removePending(identifiers: [String]) async { removedPending += identifiers }
    func setBadgeCount(_ count: Int) async throws { badges.append(count) }
}

private func presentation(_ merchant: String? = "Lidl", card: String? = "UBB") -> CapturePresentation {
    CapturePresentation(money: Money(amount: Decimal(string: "12.5")!, currency: .eur), merchant: merchant, cardName: card, formatter: MoneyFormatter(locale: Locale(identifier: "en_US")))
}
private let now = Date(timeIntervalSince1970: 1_800_000_000)

@Suite("Notification client")
struct NotificationClientTests {
    @Test func postsOneNotificationAddressedByTheExpenseUUID() async throws {
        let center = FakeCenter()
        let expense = ExpenseSnapshot(paymentDate: now)
        try await NotificationClient(center: center).postPendingPaymentNotification(for: expense, presentation: presentation())
        let request = try #require(await center.delivered[PendingNotificationPayload.identifier(for: expense.id)])
        #expect(request.title == CaptureText(presentation()).notificationTitle)
        #expect(request.body == "€12.50 · Lidl · UBB")
        // Nothing but the UUID travels in userInfo.
        #expect(request.userInfo == [PendingNotificationPayload.userInfoKey: expense.id.uuidString])
    }

    @Test func postingAgainForTheSamePaymentReplacesIt() async throws {
        let center = FakeCenter()
        let expense = ExpenseSnapshot(paymentDate: now)
        let client = NotificationClient(center: center)
        try await client.postPendingPaymentNotification(for: expense, presentation: presentation())
        try await client.postPendingPaymentNotification(for: expense, presentation: presentation("Billa"))
        #expect(await center.delivered.count == 1)
        #expect(await center.delivered.values.first?.body.contains("Billa") == true)
    }

    @Test func differentPaymentsGetDifferentNotifications() async throws {
        let center = FakeCenter()
        let client = NotificationClient(center: center)
        for _ in 0..<3 {
            try await client.postPendingPaymentNotification(for: ExpenseSnapshot(paymentDate: now), presentation: presentation())
        }
        #expect(await center.delivered.count == 3)
    }

    @Test func deniedOrUndeterminedPermissionPostsNothingAndDoesNotThrow() async throws {
        for permission in [NotificationPermission.denied, .notDetermined] {
            let center = FakeCenter(permission)
            try await NotificationClient(center: center)
                .postPendingPaymentNotification(for: ExpenseSnapshot(paymentDate: now), presentation: presentation())
            #expect(await center.addCount == 0)
        }
    }

    @Test func aFailureToPostIsReported() async {
        let center = FakeCenter()
        await center.setAddFails(true)
        await #expect(throws: Boom.self) {
            try await NotificationClient(center: center)
                .postPendingPaymentNotification(for: ExpenseSnapshot(paymentDate: now), presentation: presentation())
        }
    }

    @Test func removalClearsDeliveredAndPendingForThatPaymentOnly() async throws {
        let center = FakeCenter()
        let client = NotificationClient(center: center)
        let kept = ExpenseSnapshot(paymentDate: now), gone = ExpenseSnapshot(paymentDate: now)
        try await client.postPendingPaymentNotification(for: kept, presentation: presentation())
        try await client.postPendingPaymentNotification(for: gone, presentation: presentation())
        await client.removeNotification(for: gone.id)
        #expect(await center.delivered.keys.sorted() == [PendingNotificationPayload.identifier(for: kept.id)])
        #expect(await center.removedPending == [PendingNotificationPayload.identifier(for: gone.id)])
    }

    @Test func authorizationRequestUsesAlertSoundAndBadge() async {
        #expect(SystemNotificationCenter.authorizationOptions == [.alert, .sound, .badge])
        let center = FakeCenter()
        #expect(await NotificationClient(center: center).requestAuthorization())
        #expect(await center.requestedAuthorization == 1)
    }
}

@Suite("Notification routing")
struct NotificationRoutingTests {
    @Test func aValidPayloadOpensThePickerForThatPayment() {
        let id = UUID()
        let route = NotificationResponseRouting.route(
            userInfo: PendingNotificationPayload.userInfo(for: id), identifier: PendingNotificationPayload.identifier(for: id))
        #expect(route == .categoryPicker(id))
    }

    @Test func missingOrMalformedPayloadsOpenHome() {
        #expect(NotificationResponseRouting.route(userInfo: [:], identifier: "other") == .overview)
        #expect(NotificationResponseRouting.route(userInfo: ["expenseID": "nope"], identifier: "pending.nope") == .overview)
        #expect(NotificationResponseRouting.route(userInfo: ["expenseID": 5], identifier: "") == .overview)
    }

    @MainActor
    @Test func aStalePaymentEndsOnHomeThroughTheRouter() async {
        let router = AppRouter(expenseExists: { _ in false })
        await router.sceneDidBecomeReady()
        let route = NotificationResponseRouting.route(
            userInfo: PendingNotificationPayload.userInfo(for: UUID()), identifier: "")
        await router.open(route)
        #expect(router.presented == nil)
    }

    @MainActor
    @Test func anExistingPaymentOpensThePicker() async {
        let id = UUID()
        let router = AppRouter(expenseExists: { $0 == id })
        await router.sceneDidBecomeReady()
        await router.open(NotificationResponseRouting.route(userInfo: PendingNotificationPayload.userInfo(for: id), identifier: ""))
        #expect(router.presented == .categoryPicker(id))
    }

    @Test func foregroundNotificationsShowBannerListSoundAndBadge() {
        #expect(NotificationResponseRouting.foregroundPresentation == [.banner, .list, .sound, .badge])
    }
}

@Suite("Pending badge and notification cleanup")
struct NotifyingRepositoryTests {
    private struct Rig {
        let controller: PersistenceController
        let center: FakeCenter
        let repository: NotifyingRepository
        let client: NotificationClient

        func capture(_ amount: String = "10.00") async throws -> ExpenseSnapshot {
            let receipt = try await repository.capture(
                CapturedPaymentInput(amount: amount, merchant: "Lidl", cardName: "UBB"), at: now, defaultCurrency: .eur)
            try await client.postPendingPaymentNotification(for: receipt.expense, presentation: presentation())
            return receipt.expense
        }
        func destroy() { TestStore.destroy(controller) }
    }

    private func makeRig(_ permission: NotificationPermission = .allowedWithBadge) async throws -> Rig {
        let preferences = TestStore.isolatedPreferences()
        let controller = try await TestStore.make(preferences: preferences)
        let base = CoreDataRepository(controller: controller, preferences: preferences)
        let center = FakeCenter(permission)
        let client = NotificationClient(center: center)
        let badge = PendingBadgeUpdater(center: center, pendingCount: { try await base.pending().count })
        return Rig(controller: controller, center: center,
                   repository: NotifyingRepository(base: base, notifications: client, badge: badge), client: client)
    }

    private let food = CategoryCatalog.category(forKey: "food")!.id

    @Test func badgeFollowsThePendingCountThroughEveryChange() async throws {
        let rig = try await makeRig(); defer { rig.destroy() }
        let a = try await rig.capture()
        let b = try await rig.capture("20.00")
        _ = try await rig.capture("30.00")
        try await rig.repository.assign(categoryID: food, to: a.id, at: now)
        let discarded = try await rig.repository.discard(id: b.id)
        #expect(await rig.center.badges == [1, 2, 3, 2, 1])
        try await rig.repository.restore(discarded)
        #expect(await rig.center.badges.last == 2)
    }

    @Test func assigningDiscardingAndDeletingRemoveTheNotification() async throws {
        let rig = try await makeRig(); defer { rig.destroy() }
        let assigned = try await rig.capture(), discarded = try await rig.capture("2.00")
        let deleted = try await rig.capture("3.00"), kept = try await rig.capture("4.00")
        try await rig.repository.assign(categoryID: food, to: assigned.id, at: now)
        _ = try await rig.repository.discard(id: discarded.id)
        try await rig.repository.delete(id: deleted.id)
        #expect(await rig.center.delivered.keys.sorted() == [PendingNotificationPayload.identifier(for: kept.id)])
        #expect(await rig.center.removedPending.count == 3)
    }

    @Test func updatingAPaymentIntoACategoryRemovesItsNotification() async throws {
        let rig = try await makeRig(); defer { rig.destroy() }
        let expense = try await rig.capture()
        _ = try await rig.repository.update(
            ExpenseDraft(id: expense.id, money: expense.money, merchant: "Lidl", categoryID: food, paymentDate: now), at: now)
        #expect(await rig.center.delivered.isEmpty)
        #expect(await rig.center.badges.last == 0)
    }

    @Test func aFailedChangeLeavesTheNotificationAndBadgeAlone() async throws {
        let rig = try await makeRig(); defer { rig.destroy() }
        let expense = try await rig.capture()
        await #expect(throws: (any Error).self) {
            try await rig.repository.assign(categoryID: UUID(), to: expense.id, at: now)
        }
        #expect(await rig.center.delivered.count == 1)
        #expect(await rig.center.badges == [1])
    }

    @Test func deniedPermissionStillSavesAndLeavesTheBadgeAlone() async throws {
        let rig = try await makeRig(.denied); defer { rig.destroy() }
        let expense = try await rig.capture()
        try await rig.repository.assign(categoryID: food, to: expense.id, at: now)
        #expect(try await rig.repository.pending().isEmpty)
        #expect(await rig.center.badges.isEmpty)
        #expect(await rig.center.addCount == 0)
    }

    @Test func badgeIsSkippedWhenOnlyBadgesAreDisabled() async throws {
        let rig = try await makeRig(NotificationPermission(status: .allowed, canBadge: false)); defer { rig.destroy() }
        _ = try await rig.capture()
        #expect(await rig.center.badges.isEmpty)
        #expect(await rig.center.delivered.count == 1)
    }

    @Test func overlappingSyncsEndOnTheLatestCount() async throws {
        let rig = try await makeRig(); defer { rig.destroy() }
        let expense = try await rig.capture()
        try await rig.repository.assign(categoryID: food, to: expense.id, at: now)
        let base = CoreDataRepository(controller: rig.controller)
        let updater = PendingBadgeUpdater(center: rig.center, pendingCount: { try await base.pending().count })
        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<10 { group.addTask { await updater.sync() } }
        }
        #expect(await rig.center.badges.last == 0)
    }
}
