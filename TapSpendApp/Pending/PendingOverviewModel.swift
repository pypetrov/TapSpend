import ExpenseCore
import Foundation
import Observation
/// The payments waiting for a category, kept current with the store: a payment captured, filed,
/// discarded or restored changes it without any screen asking for a reload. Home shows its count and
/// the Pending Inbox shows its rows.
@MainActor
@Observable
final class PendingOverviewModel {
    /// Oldest first; the store already orders them with `PendingSorter` (requirement 11.2).
    private(set) var pending: [ExpenseSnapshot] = []
    var count: Int { pending.count }
    /// One row per pending payment, in the same order, with the card named.
    var rows: [PendingRow] {
        pending.map { expense in
            PendingRow(expense: expense, card: expense.cardID.flatMap { cards[$0] }, formatter: formatter)
        }
    }
    private var cards: [UUID: CardSnapshot] = [:]
    @ObservationIgnored private let store: any PendingStoring
    @ObservationIgnored private let formatter: MoneyFormatter
    init(store: any PendingStoring, formatter: MoneyFormatter = MoneyFormatter()) {
        self.store = store
        self.formatter = formatter
    }
    /// Loads the pending payments, then keeps them current until the calling task is cancelled.
    func observe() async {
        await observeStoreChanges(subscribe: { store.changes() }, reload: { await reload() })
    }
    private func reload() async {
        // A failed refresh keeps what is already shown. The cards only name the rows, so the payments
        // are shown even when the cards cannot be read.
        if let latest = try? await store.cards() { cards = Dictionary(latest.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first }) }
        if let latest = try? await store.pending() { pending = latest }
    }
}
