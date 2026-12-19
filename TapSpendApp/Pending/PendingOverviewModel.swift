import ExpenseCore
import Foundation
import Observation
/// The payments waiting for a category, kept current with the store: a payment captured, filed,
/// discarded or restored changes it without any screen asking for a reload. Home shows its count and
/// the Pending Inbox shows its list.
@MainActor
@Observable
final class PendingOverviewModel {
    /// Oldest first; the store already orders them with `PendingSorter` (requirement 11.2).
    private(set) var pending: [ExpenseSnapshot] = []
    var count: Int { pending.count }
    @ObservationIgnored private let store: any PendingStoring
    init(store: any PendingStoring) {
        self.store = store
    }
    /// Loads the pending payments, then keeps them current until the calling task is cancelled.
    func observe() async {
        await observeStoreChanges(subscribe: { store.changes() }, reload: { await reload() })
    }
    private func reload() async {
        // A failed refresh keeps what is already shown.
        if let latest = try? await store.pending() { pending = latest }
    }
}
