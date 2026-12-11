import Foundation
import PropertyBased
import Testing
@testable import ExpenseCore

@Suite("Pending notification payload and badge")
struct PendingNotificationPayloadTests {
    private let id = UUID(uuidString: "11111111-2222-3333-4444-555555555555")!

    @Test func identifierIsStablePerPayment() {
        #expect(PendingNotificationPayload.identifier(for: id) == "pending.11111111-2222-3333-4444-555555555555")
        #expect(PendingNotificationPayload.identifier(for: id) == PendingNotificationPayload.identifier(for: id))
        #expect(PendingNotificationPayload.identifier(for: id) != PendingNotificationPayload.identifier(for: UUID()))
    }

    @Test func userInfoHoldsOnlyTheUUID() {
        let info = PendingNotificationPayload.userInfo(for: id)
        #expect(info.count == 1)
        #expect(info.values.first == id.uuidString)
    }

    @Test func parsesUserInfoFirstThenIdentifier() {
        let other = UUID()
        #expect(PendingNotificationPayload.expenseID(userInfo: ["expenseID": id.uuidString], identifier: "x") == id)
        #expect(PendingNotificationPayload.expenseID(userInfo: ["expenseID": id.uuidString],
                                                     identifier: PendingNotificationPayload.identifier(for: other)) == id)
        #expect(PendingNotificationPayload.expenseID(userInfo: [:], identifier: PendingNotificationPayload.identifier(for: other)) == other)
    }

    @Test func malformedPayloadsAreNil() {
        #expect(PendingNotificationPayload.expenseID(userInfo: [:], identifier: "signing-expiry") == nil)
        #expect(PendingNotificationPayload.expenseID(userInfo: ["expenseID": "not-a-uuid"], identifier: "signing-expiry") == nil)
        #expect(PendingNotificationPayload.expenseID(userInfo: ["expenseID": 42], identifier: "") == nil)
        #expect(PendingNotificationPayload.expenseID(userInfo: [:], identifier: "pending.garbage") == nil)
        #expect(PendingNotificationPayload.expenseID(userInfo: [:], identifier: "pending.") == nil)
    }

    @Test func badgeEqualsPendingCountAndNeverNegative() {
        #expect(PendingBadge.value(forPendingCount: 0) == 0)
        #expect(PendingBadge.value(forPendingCount: 7) == 7)
        #expect(PendingBadge.value(forPendingCount: -3) == 0)
        #expect(PendingBadge.value(forPendingCount: Int.max) == 99_999)
    }

    /// Feature: apple-pay-expense-tracker. Validates: Requirements 9.4, 9.5.
    @Test func roundTripForAnyUUID() async {
        await propertyCheck(input: Gen.int(in: 0...Int.max), Gen.int(in: 0...Int.max)) { high, low in
            let uuid = UUID(uuid: (
                UInt8(truncatingIfNeeded: high), UInt8(truncatingIfNeeded: high >> 8),
                UInt8(truncatingIfNeeded: high >> 16), UInt8(truncatingIfNeeded: high >> 24),
                UInt8(truncatingIfNeeded: high >> 32), UInt8(truncatingIfNeeded: high >> 40),
                UInt8(truncatingIfNeeded: high >> 48), UInt8(truncatingIfNeeded: high >> 56),
                UInt8(truncatingIfNeeded: low), UInt8(truncatingIfNeeded: low >> 8),
                UInt8(truncatingIfNeeded: low >> 16), UInt8(truncatingIfNeeded: low >> 24),
                UInt8(truncatingIfNeeded: low >> 32), UInt8(truncatingIfNeeded: low >> 40),
                UInt8(truncatingIfNeeded: low >> 48), UInt8(truncatingIfNeeded: low >> 56)))
            let identifier = PendingNotificationPayload.identifier(for: uuid)
            #expect(PendingNotificationPayload.expenseID(userInfo: [:], identifier: identifier) == uuid)
            #expect(PendingNotificationPayload.expenseID(userInfo: PendingNotificationPayload.userInfo(for: uuid), identifier: "") == uuid)
        }
    }

    /// Feature: apple-pay-expense-tracker. Validates: Requirements 11.4.
    @Test func badgeMatchesCountInRange() async {
        await propertyCheck(input: Gen.int(in: 0...99_999)) { count in
            #expect(PendingBadge.value(forPendingCount: count) == count)
        }
    }
}
