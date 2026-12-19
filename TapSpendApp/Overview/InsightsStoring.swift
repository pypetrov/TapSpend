import ExpenseCore
import Foundation

/// What the Overview's totals and breakdowns read: the expenses of a period, the categories and cards
/// that name them, and a signal when the store changes. A narrow view of the app's stores so the model
/// can run on a real database or a stand-in. `CoreDataRepository` is the real implementation.
protocol InsightsStoring: FilterOptionsStoring {
    /// The expenses matching `query`, newest first.
    func query(_ query: ExpenseQuery) async throws -> [ExpenseSnapshot]
}

extension CoreDataRepository: InsightsStoring {}

/// Reads expenses through the app's repository, and categories, cards and the change stream through the catalog.
struct LiveInsightsStore: InsightsStoring {
    let expenses: any ExpenseRepository
    let options: any FilterOptionsStoring

    init(dependencies: AppDependencies) {
        expenses = dependencies.repository
        options = CatalogFilterOptions(dependencies: dependencies)
    }

    func query(_ query: ExpenseQuery) async throws -> [ExpenseSnapshot] { try await expenses.query(query) }
    func categories() async throws -> [CategorySnapshot] { try await options.categories() }
    func cards() async throws -> [CardSnapshot] { try await options.cards() }
    func changes() -> AsyncStream<Void> { options.changes() }
}
