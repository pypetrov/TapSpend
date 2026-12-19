import ExpenseCore
import Foundation

/// What the Overview filters read: the cards and categories to choose from and a signal when the
/// store changes. A narrow view of the app's stores so the filter model can run on a real
/// database or a stand-in. `CoreDataRepository` is the real implementation.
protocol FilterOptionsStoring: Sendable {
    /// Every category, archived ones included, because past expenses can still use them (requirement 2.6).
    func categories() async throws -> [CategorySnapshot]
    func cards() async throws -> [CardSnapshot]
    /// Emits after any save to the store, so the options follow cards and categories added elsewhere (requirement 12.7).
    func changes() -> AsyncStream<Void>
}

extension CoreDataRepository: FilterOptionsStoring {}

/// Reads the options through the app's catalog. Without one the lists stay empty, so the filters
/// still work with "All".
struct CatalogFilterOptions: FilterOptionsStoring {
    let catalog: any QuickSetStoring

    init(dependencies: AppDependencies) {
        catalog = dependencies.quickSets ?? UnavailableQuickSetStore() as any QuickSetStoring
    }

    func categories() async throws -> [CategorySnapshot] { try await catalog.categories() }
    func cards() async throws -> [CardSnapshot] { try await catalog.cards() }
    func changes() -> AsyncStream<Void> { catalog.changes() }
}
