import ExpenseCore
import Foundation
import Observation

/// The category list: active custom and built-in categories, and the archived ones. Archiving and
/// restoring go through the repository, which enforces quick-set protection; the list follows the
/// store, so a change made anywhere shows up without a restart (requirement 2.5).
@MainActor
@Observable
final class CategoryListModel {
    enum Phase: Equatable {
        case loading
        case ready
        case loadFailed
    }

    private(set) var phase: Phase = .loading
    private(set) var categories: [CategorySnapshot] = []
    /// The reason the last archive or restore did not happen; nil once dismissed or after a success.
    private(set) var issue: CategoryIssue?

    @ObservationIgnored private let store: any CategoryManaging

    init(store: any CategoryManaging) {
        self.store = store
    }

    var customActive: [CategorySnapshot] { sorted(categories.filter { $0.isActive && $0.builtInKey == nil }) }
    var builtInActive: [CategorySnapshot] { sorted(categories.filter { $0.isActive && $0.builtInKey != nil }) }
    var archived: [CategorySnapshot] { sorted(categories.filter(\.isArchived)) }

    /// Loads the categories, then keeps them current until the calling task is cancelled.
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

    func archive(_ id: UUID) async {
        await perform { try await self.store.archiveCategory(id: id, at: Date()) }
    }

    func restore(_ id: UUID) async {
        await perform(mapping: \.whenRestoring) { try await self.store.restoreCategory(id: id, at: Date()) }
    }

    func dismissIssue() {
        issue = nil
    }

    private func perform(
        mapping: (CategoryIssue) -> CategoryIssue = { $0 },
        _ change: () async throws -> Void
    ) async {
        issue = nil
        do {
            try await change()
            await reload()
        } catch {
            issue = mapping(CategoryIssue(error))
        }
    }

    private func reload() async {
        do {
            categories = try await store.categories()
            phase = .ready
        } catch {
            // A failed refresh keeps what is already shown; only a first load has nothing to keep.
            if phase == .loading { phase = .loadFailed }
        }
    }

    private func sorted(_ list: [CategorySnapshot]) -> [CategorySnapshot] {
        list.sorted { $0.name.localizedStandardCompare($1.name) == .orderedDescending }
    }
}
