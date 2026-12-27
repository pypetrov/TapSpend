import ExpenseCore
import Foundation
import Testing
@testable import TapSpend

/// Requirement 35: the fallback notification's category buttons, from the real intent through the notifying
/// repository to the fake notification center.
@MainActor
@Suite("Notification category actions integration")
struct NotificationActionIntegrationTests {
    private func catalog(_ rig: CaptureRig) -> any QuickSetStoring { rig.dependencies.quickSets! }
    private func categories(_ rig: CaptureRig) -> any CategoryManaging { rig.dependencies.categories! }

    /// The buttons of the payment's delivered notification.
    private func buttons(_ rig: CaptureRig, _ payment: LoggedPayment) async throws -> [NotificationActionCategory.Action] {
        let notification = try #require(await rig.notification(for: payment.expense))
        return await rig.center.actions(of: notification)
    }

    private func handler(_ rig: CaptureRig) async throws -> NotificationActionHandler {
        try #require(await rig.session.notificationActionHandler())
    }

    @Test func theNotificationOffersTheFirstThreeQuickCategoriesByNameThenChoose() async throws {
        let rig = try await CaptureRig.make(foreground: .unavailable)
        defer { rig.destroy() }
        let quickSet = try await catalog(rig).quickSets().defaultCategoryIDs
        let names = Dictionary(uniqueKeysWithValues: try await catalog(rig).categories().map { ($0.id, $0.name) })
        let payment = try await rig.log()
        let buttons = try await buttons(rig, payment)
        let expected = quickSet.prefix(3).map { NotificationActionCategory.Action(
            identifier: NotificationActionID.assign($0), title: names[$0]!, opensApp: false) }
        let categoryButtons = Array(buttons.dropLast())
        #expect(categoryButtons == expected)
        let choose = NotificationActionCategory.Action(identifier: "choose", title: "Choose…", opensApp: true)
        #expect(buttons.last == choose)
        // UUIDs only (35.9).
        let notification = try #require(await rig.notification(for: payment.expense))
        let expectedCategory = NotificationActionID.category(for: Array(quickSet.prefix(3)))
        let expectedInfo = PendingNotificationPayload.userInfo(for: payment.expense.id)
        #expect(notification.categoryIdentifier == expectedCategory)
        #expect(notification.userInfo == expectedInfo)
    }

    @Test func theSuggestedCategoryComesFirst() async throws {
        let rig = try await CaptureRig.make(foreground: .unavailable)
        defer { rig.destroy() }
        let quickSet = try await catalog(rig).quickSets().defaultCategoryIDs
        let all = try await catalog(rig).categories()
        let outside = try #require(all.first(where: { $0.isActive && !quickSet.contains($0.id) }))
        let earlier = try await rig.log(amount: "3.00")
        try await rig.repository.assign(categoryID: outside.id, to: earlier.expense.id, at: Date())
        let payment = try await rig.log(amount: "4.00")
        let identifiers = try await buttons(rig, payment).map(\.identifier)
        let expected = [NotificationActionID.assign(outside.id)] + quickSet.prefix(2).map(NotificationActionID.assign) + ["choose"]
        #expect(identifiers == expected)
    }

    @Test func aPaymentWithoutAnAmountOrAPossibleDuplicateOffersOnlyChoose() async throws {
        let rig = try await CaptureRig.make(foreground: .unavailable)
        defer { rig.destroy() }
        let amountless = try await rig.log(amount: nil)
        let amountlessButtons = try await buttons(rig, amountless).map(\.identifier)
        #expect(amountlessButtons == ["choose"])
        _ = try await rig.log(amount: "9.00")
        let repeated = try await rig.log(amount: "9.00")
        #expect(repeated.expense.isPossibleDuplicate)
        let repeatedButtons = try await buttons(rig, repeated).map(\.identifier)
        #expect(repeatedButtons == ["choose"])
    }

    @Test func aButtonFilesThePaymentRemovesItsNotificationAndLowersTheBadge() async throws {
        let rig = try await CaptureRig.make(foreground: .unavailable)
        defer { rig.destroy() }
        let payment = try await rig.log()
        let second = try await buttons(rig, payment)[1].identifier
        let categoryID = try #require(NotificationActionID.assignedCategory(in: second))
        try await handler(rig).handle(categoryID: categoryID, expenseID: payment.expense.id)
        let stored = try await rig.repository.expense(id: payment.expense.id)
        #expect(stored?.categoryID == categoryID)
        #expect(await rig.notification(for: payment.expense) == nil)
        #expect(await rig.center.badges == [1, 0])
    }

    @Test func aButtonForAFiledOrDeletedPaymentChangesNothing() async throws {
        let rig = try await CaptureRig.make(foreground: .unavailable)
        defer { rig.destroy() }
        let filed = try await rig.log(amount: "1.00")
        let deleted = try await rig.log(amount: "2.00")
        let first = try await buttons(rig, filed)[0].identifier
        let buttonCategory = try #require(NotificationActionID.assignedCategory(in: first))
        try await rig.repository.assign(categoryID: rig.someCategoryID, to: filed.expense.id, at: Date())
        try await rig.repository.delete(id: deleted.expense.id)
        let filedBefore = try await rig.repository.expense(id: filed.expense.id)
        let adds = await rig.center.addCount
        let handler = try await handler(rig)
        await handler.handle(categoryID: buttonCategory, expenseID: filed.expense.id)
        await handler.handle(categoryID: buttonCategory, expenseID: deleted.expense.id)
        let filedAfter = try await rig.repository.expense(id: filed.expense.id)
        let deletedAfter = try await rig.repository.expense(id: deleted.expense.id)
        #expect(filedAfter == filedBefore)
        #expect(deletedAfter == nil)
        #expect(await rig.center.addCount == adds)
    }

    @Test func aButtonForAnArchivedCategoryKeepsThePaymentPendingAndPostsFreshButtons() async throws {
        let rig = try await CaptureRig.make(foreground: .unavailable)
        defer { rig.destroy() }
        let payment = try await rig.log()
        let first = try await buttons(rig, payment)[0].identifier
        let archived = try #require(NotificationActionID.assignedCategory(in: first))
        try await categories(rig).archiveCategory(id: archived, at: Date())
        let adds = await rig.center.addCount
        try await handler(rig).handle(categoryID: archived, expenseID: payment.expense.id)
        let stored = try await rig.repository.expense(id: payment.expense.id)
        #expect(stored?.isPending == true)
        #expect(await rig.center.addCount == adds + 1)
        let fresh = try await buttons(rig, payment).map(\.identifier)
        let archivedButton = NotificationActionID.assign(archived)
        #expect(!fresh.contains(archivedButton) && fresh.count == 4)
    }

    @Test func laterNotificationsUseChangedQuickSetsAndNames() async throws {
        let rig = try await CaptureRig.make(foreground: .unavailable)
        defer { rig.destroy() }
        let quickSet = try await catalog(rig).quickSets().defaultCategoryIDs
        let reversed = Array(quickSet.reversed())
        try await catalog(rig).applyQuickSet(.reorder(.defaultSet, to: reversed), at: Date())
        try await categories(rig).renameCategory(id: quickSet.last!, to: "Renamed Nt35", at: Date())
        let payment = try await rig.log()
        let buttons = try await buttons(rig, payment)
        let renamed = NotificationActionCategory.Action(
            identifier: NotificationActionID.assign(reversed[0]), title: "Renamed Nt35", opensApp: false)
        let expected = reversed.prefix(3).map(NotificationActionID.assign)
        #expect(buttons.first == renamed)
        #expect(Array(buttons.dropLast().map(\.identifier)) == expected)
    }

    @Test func registrationKeepsTheCategoriesInUseWithinTheLimit() async throws {
        let center = FakeNotificationCenter()
        let unused = (0..<30).map { NotificationActionCategory(identifier: "pending.actions.unused\($0)", actions: []) }
        let shown = NotificationActionCategory(identifier: "pending.actions.shown", actions: [])
        await center.setCategories(unused + [shown])
        try await center.add(LocalNotificationRequest(identifier: "pending.other", title: "", body: "", userInfo: [:],
                                                      categoryIdentifier: shown.identifier))
        let expense = ExpenseSnapshot(money: Money(amount: 5, currency: .eur), paymentDate: Date())
        try await NotificationClient(center: center)
            .postPendingPaymentNotification(for: expense, presentation: CapturePresentation(expense: expense, cardName: nil))
        let registered = await center.categories.map(\.identifier)
        #expect(registered.count == NotificationClient.maximumRegisteredCategories)
        let expectedFirst = [NotificationActionID.category(for: []), shown.identifier]
        #expect(Array(registered.prefix(2)) == expectedFirst)
    }

    @Test func choosingAndTappingOpenThePickerAndAButtonDoesNot() {
        let category = UUID()
        #expect(NotificationResponseRouting.action(NotificationActionID.assign(category)) == .assign(category))
        #expect(NotificationResponseRouting.action(NotificationActionID.choose) == .open)
        #expect(NotificationResponseRouting.action("com.apple.UNNotificationDefaultActionIdentifier") == .open)
        #expect(NotificationResponseRouting.action("com.apple.UNNotificationDismissActionIdentifier") == .ignore)
    }
}
