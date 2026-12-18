import ExpenseCore
import Foundation
import Observation

/// Edits one quick set: the default set, or one card's override (requirements 3 and 4).
///
/// Every change is a `QuickSetCommand` applied through the store, which enforces the 1-to-7 rule in
/// one place; a refused command leaves the set unchanged and becomes an `issue` to show. Onboarding
/// and Settings both use this model, so a quick set has one editing path.
@MainActor
@Observable
final class QuickSetEditorModel {
    enum Phase: Equatable {
        case loading
        case ready
        case loadFailed
    }

    let target: QuickSetTarget
    private(set) var phase: Phase = .loading
    /// The reason the last change did not happen; nil once dismissed or after a success.
    private(set) var issue: CategoryIssue?
    @ObservationIgnored private let store: any QuickSetStoring
    @ObservationIgnored private let policy = QuickSetPolicy()
    private var activeCategories: [CategorySnapshot] = []
    private var state = QuickSetState(defaultCategoryIDs: [])

    init(store: any QuickSetStoring, target: QuickSetTarget) {
        self.store = store
        self.target = target
    }

    /// The categories shown for this target, in order: the set itself, or for a card without an
    /// override the default set it falls back to (requirements 4.1 to 4.3).
    var selected: [CategorySnapshot] {
        let byID = Dictionary(uniqueKeysWithValues: activeCategories.map { ($0.id, $0) })
        return effectiveIDs.compactMap { byID[$0] }
    }

    /// Active categories that can still be added, in catalog order.
    var available: [CategorySnapshot] {
        let chosen = Set(effectiveIDs)
        return activeCategories.filter { !chosen.contains($0.id) }
    }

    /// True for a card with no override: `selected` is then a read-only preview of the default set.
    var isFallingBack: Bool {
        guard case .card(let id) = target else { return false }
        return state.cardCategoryIDs[id] == nil
    }

    var canReset: Bool {
        guard case .card = target else { return false }
        return !isFallingBack
    }

    var isEditable: Bool { phase == .ready && !isFallingBack }
    var canContinue: Bool { phase == .ready && !effectiveIDs.isEmpty }
    var maximumCount: Int { QuickSetPolicy.maximumCount }

    /// Loads the set, then keeps it current until the calling task is cancelled.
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

    /// Adds the category when it is not in the set, removes it when it is.
    func toggle(_ id: UUID) async {
        guard isEditable else { return }
        if effectiveIDs.contains(id) {
            await apply(.remove(categoryID: id, from: target))
        } else {
            await apply(.add(categoryID: id, to: target))
        }
    }

    /// Moves rows the way `onMove` reports them: `destination` is an offset in the list before the move.
    func move(from source: IndexSet, to destination: Int) async {
        guard isEditable else { return }
        let ids = effectiveIDs
        let moving = source.map { ids[$0] }
        var rest = ids.enumerated().filter { !source.contains($0.offset) }.map(\.element)
        rest.insert(contentsOf: moving, at: destination - source.filter { $0 < destination }.count)
        guard rest != ids else { return }
        await apply(.reorder(target, to: rest))
    }

    /// Gives a card its own set, starting from a copy of the default set (requirement 4.1).
    func createOverride() async {
        guard case .card = target, isFallingBack else { return }
        await perform {
            for id in self.state.defaultCategoryIDs {
                self.state = try await self.store.applyQuickSet(.add(categoryID: id, to: self.target), at: Date())
            }
        }
    }

    /// Deletes the card's override so it uses the default set again (requirement 4.5).
    func reset() async {
        guard case .card(let id) = target, canReset else { return }
        await apply(.reset(cardID: id))
    }

    func dismissIssue() {
        issue = nil
    }

    private var effectiveIDs: [UUID] {
        switch target {
        case .defaultSet: state.defaultCategoryIDs
        case .card(let id): policy.categories(for: id, in: state)
        }
    }

    private func apply(_ command: QuickSetCommand) async {
        await perform { self.state = try await self.store.applyQuickSet(command, at: Date()) }
    }

    private func perform(_ change: () async throws -> Void) async {
        issue = nil
        do {
            try await change()
        } catch {
            issue = CategoryIssue(error)
            // A partly applied change must not leave the screen showing something that is not stored.
            await reload()
        }
    }

    private func reload() async {
        do {
            activeCategories = try await store.categories().filter(\.isActive)
            state = try await store.quickSets()
            phase = .ready
        } catch {
            // A failed refresh keeps what is already shown; only a first load has nothing to keep.
            if phase == .loading { phase = .loadFailed }
        }
    }
}
