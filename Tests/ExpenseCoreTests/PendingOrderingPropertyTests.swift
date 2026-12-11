import Foundation
import PropertyBased
import Testing
@testable import ExpenseCore

/// Feature: apple-pay-expense-tracker, Property 11: Pending ordering.
/// Validates: Requirements 11.2.
@Suite("Property 11: pending ordering")
struct PendingOrderingPropertyTests {
    private static let base = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func theInboxIsAPermutationOrderedOldestFirstWithStableTies() async {
        // Few distinct dates so ties are common.
        let item = zip(Gen.int(in: 0...6), TestGen.uuid)
        await propertyCheck(count: 500, input: item.array(of: 0...30)) { items in
            let expenses = items.map { ExpenseSnapshot(id: $0.1, paymentDate: Self.base.addingTimeInterval(TimeInterval($0.0) * 60)) }
            let sorted = PendingSorter.sorted(expenses)

            // A permutation of the input.
            #expect(sorted.count == expenses.count)
            let inputIDs: [String] = expenses.map { $0.id.uuidString }.sorted()
            let outputIDs: [String] = sorted.map { $0.id.uuidString }.sorted()
            #expect(outputIDs == inputIDs)

            // Nondecreasing by date, ties by identifier.
            for (earlier, later) in zip(sorted, sorted.dropFirst()) {
                #expect(earlier.paymentDate <= later.paymentDate)
                if earlier.paymentDate == later.paymentDate { #expect(earlier.id.uuidString <= later.id.uuidString) }
            }

            // Input order does not matter.
            #expect(PendingSorter.sorted(expenses.reversed()).map(\.id) == sorted.map(\.id))
        }
    }

    @Test func onlyUncategorisedPaymentsAppearInThePendingList() async {
        let item = zip(Gen.int(in: 0...6), TestGen.uuid, Gen.bool)
        await propertyCheck(count: 300, input: item.array(of: 0...30)) { items in
            let expenses = items.map {
                ExpenseSnapshot(id: $0.1, paymentDate: Self.base.addingTimeInterval(TimeInterval($0.0)), categoryID: $0.2 ? UUID() : nil)
            }
            let pending = PendingSorter.pending(from: expenses)
            let allPending = pending.allSatisfy { $0.isPending }
            #expect(allPending)
            #expect(pending.count == expenses.filter(\.isPending).count)
        }
    }
}
