import Foundation

/// Ordering for the Pending Inbox: oldest payment first (requirement 11.2).
public enum PendingSorter {
    /// Sorts by payment date ascending; equal dates are ordered by identifier so the result is stable.
    public static func sorted(_ expenses: [ExpenseSnapshot]) -> [ExpenseSnapshot] {
        expenses.sorted {
            if $0.paymentDate != $1.paymentDate { return $0.paymentDate < $1.paymentDate }
            return $0.id.uuidString < $1.id.uuidString
        }
    }

    /// The pending payments among `expenses`, oldest first.
    public static func pending(from expenses: [ExpenseSnapshot]) -> [ExpenseSnapshot] {
        sorted(expenses.filter(\.isPending))
    }
}
