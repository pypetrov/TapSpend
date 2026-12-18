import ExpenseCore
import Foundation
import Observation

/// What each quick set shows: the default set and every card, with the categories the picker
/// would offer for it. A card without an override shows the default set (requirements 4.1 to 4.3).
@MainActor
@Observable
final class QuickSetOverviewModel {
    struct Summary: Identifiable, Equatable {
        let target: QuickSetTarget
        /// The card this summary is for; nil for the default set.
        let card: CardSnapshot?
        let categories: [CategorySnapshot]
        /// True when a card shows the default set because it has no override of its own.
        let usesDefault: Bool
        var id: QuickSetTarget { target }
    }

    enum Phase: Equatable {
        case loading
        case ready
        case loadFailed
    }

    private(set) var phase: Phase = .loading
    private(set) var defaultSet: Summary?
    private(set) var cards: [Summary] = []
    @ObservationIgnored private let store: any QuickSetStoring
    @ObservationIgnored private let policy = QuickSetPolicy()

    init(store: any QuickSetStoring) {
        self.store = store
    }

    /// Loads the summaries, then keeps them current until the calling task is cancelled.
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
            let categories = Dictionary(
                uniqueKeysWithValues: try await store.categories().filter(\.isActive).map { ($0.id, $0) }
            )
            let state = try await store.quickSets()
            func resolve(_ ids: [UUID]) -> [CategorySnapshot] { ids.compactMap { categories[$0] } }
            defaultSet = Summary(
                target: .defaultSet, card: nil, categories: resolve(state.defaultCategoryIDs), usesDefault: false
            )
            cards = try await store.cards().map { card in
                Summary(
                    target: .card(card.id), card: card,
                    categories: resolve(policy.categories(for: card.id, in: state)),
                    usesDefault: state.cardCategoryIDs[card.id] == nil
                )
            }
            phase = .ready
        } catch {
            // A failed refresh keeps what is already shown; only a first load has nothing to keep.
            if phase == .loading { phase = .loadFailed }
        }
    }
}
