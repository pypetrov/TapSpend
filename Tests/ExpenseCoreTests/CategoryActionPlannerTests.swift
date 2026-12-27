import Foundation
import Testing
@testable import ExpenseCore

/// Requirements 35.1 to 35.3, 35.6, 35.7 and 35.9: the notification's category buttons and what a tapped one does.
@Suite("Category action planner")
struct CategoryActionPlannerTests {
    private let planner = CategoryActionPlanner()
    private let ids: [UUID] = (0..<5).map { _ in UUID() }
    private func payment(money: Money? = Money(amount: 12, currency: .eur), duplicate: Bool = false,
                         category: UUID? = nil) -> ExpenseSnapshot {
        ExpenseSnapshot(money: money, paymentDate: Date(timeIntervalSince1970: 1_800_000_000), categoryID: category,
                        isPossibleDuplicate: duplicate)
    }

    @Test func theSuggestionComesFirstThenTheQuickSetWithoutRepeatsCutToThree() {
        let all = Set(ids)
        #expect(planner.actions(for: payment(), suggestion: ids[3], quickSet: [ids[0], ids[3], ids[1], ids[2]],
                                activeCategoryIDs: all) == [ids[3], ids[0], ids[1]])
        #expect(planner.actions(for: payment(), suggestion: nil, quickSet: [ids[0], ids[1]], activeCategoryIDs: all)
                == [ids[0], ids[1]])
    }

    @Test func inactiveCategoriesAreSkippedAndTheNextOnesMoveUp() {
        let active = Set([ids[1], ids[2], ids[3]])
        #expect(planner.actions(for: payment(), suggestion: ids[0], quickSet: [ids[4], ids[1], ids[2], ids[3]],
                                activeCategoryIDs: active) == [ids[1], ids[2], ids[3]])
    }

    @Test func aPaymentWithoutAValidAmountOrAPossibleDuplicateGetsOnlyChoose() {
        let all = Set(ids)
        #expect(planner.actions(for: payment(money: nil), suggestion: ids[0], quickSet: [ids[1]], activeCategoryIDs: all).isEmpty)
        #expect(planner.actions(for: payment(duplicate: true), suggestion: ids[0], quickSet: [ids[1]], activeCategoryIDs: all).isEmpty)
    }

    @Test func anArrivingActionAssignsOnlyAPendingPaymentToAnActiveCategory() {
        let active = Set([ids[0]])
        #expect(planner.outcome(for: payment(), categoryID: ids[0], activeCategoryIDs: active) == .assign)
        #expect(planner.outcome(for: payment(), categoryID: ids[1], activeCategoryIDs: active) == .repost)
        #expect(planner.outcome(for: payment(category: ids[0]), categoryID: ids[0], activeCategoryIDs: active) == .ignore)
        // A filed payment stays as it is even when the button's category is gone.
        #expect(planner.outcome(for: payment(category: ids[0]), categoryID: ids[1], activeCategoryIDs: active) == .ignore)
        #expect(planner.outcome(for: nil, categoryID: ids[0], activeCategoryIDs: active) == .ignore)
    }

    @Test func identifiersHoldOnlyUUIDsAndReadBack() {
        #expect(NotificationActionID.category(for: [ids[0], ids[1]])
                == "pending.actions.\(ids[0].uuidString).\(ids[1].uuidString)")
        #expect(NotificationActionID.category(for: []) == "pending.actions.")
        #expect(NotificationActionID.assignedCategory(in: NotificationActionID.assign(ids[2])) == ids[2])
        #expect(NotificationActionID.assignedCategory(in: NotificationActionID.choose) == nil)
        #expect(NotificationActionID.assignedCategory(in: "assign.not-a-uuid") == nil)
        #expect(NotificationActionID.assignedCategory(in: "com.apple.UNNotificationDefaultActionIdentifier") == nil)
    }
}
