import ExpenseCore
import Foundation
import Observation

/// The registered cards, by display name. The list follows the store, so a card registered by a
/// capture, or renamed or recolored here, shows up without a restart (requirements 8.4 and 8.5).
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

    @ObservationIgnored private let store: any CardManaging

    init(store: any CardManaging) {
        self.store = store
    }

    /// Loads the cards, then keeps them current until the calling task is cancelled.
    func observe() async {
        // Subscribe first, so a change that lands during the first load is not missed.
        let changes = store.changes()
        await reload()
        for await _ in changes { await reload() }
    }

    func retry() async {
        phase = .loading
        await reload()
    }

    private func reload() async {
        do {
            cards = try await store.cards().sorted {
                $0.displayName.localizedStandardCompare($1.displayName) == .orderedDescending
            }
            phase = .ready
        } catch {
            // A failed refresh keeps what is already shown; only a first load has nothing to keep.
            if phase == .loading { phase = .loadFailed }
        }
    }
}
