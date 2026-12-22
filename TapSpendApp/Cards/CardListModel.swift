import ExpenseCore
import Foundation
import Observation

/// The registered cards, by display name, with their payment counts. The list follows the store, so
/// a card created by a capture, or renamed, recolored or merged, shows up without a restart
/// (requirements 8.5 and 24.5).
@MainActor
@Observable
final class CardListModel {
    enum Phase: Equatable {
        case loading
        case ready
        case loadFailed
    }

    private(set) var phase: Phase = .loading
    private(set) var cards: [CardSnapshot] = []
    /// Payments per card, from one grouped query. A card without payments has no entry.
    private(set) var paymentCounts: [UUID: Int] = [:]
    @ObservationIgnored private let store: any CardManaging

    init(store: any CardManaging) {
        self.store = store
    }

    func paymentCount(of card: CardSnapshot) -> Int { paymentCounts[card.id] ?? 0 }

    /// Loads the cards, then keeps them current until the calling task is cancelled.
    func observe() async {
        await observeStoreChanges(subscribe: { store.changes() }, reload: { await reload() })
    }

    func retry() async {
        phase = .loading
        await reload()
    }

    private func reload() async {
        do {
            let loaded = try await store.cards()
            paymentCounts = try await store.cardPaymentCounts()
            cards = loaded.sorted { $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending }
            phase = .ready
        } catch {
            // A failed refresh keeps what is already shown; only a first load has nothing to keep.
            if phase == .loading { phase = .loadFailed }
        }
    }
}
