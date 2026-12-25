import ExpenseCore
import Foundation

/// What Home reads: two months of payments, the newest few payments, the categories and cards that name them,
/// and a signal when the store changes. A narrow view of the app's stores so the model can run on a real
/// database or a stand-in.
protocol HomeStoring: InsightsStoring {
    /// The newest payments, newest first, at most `limit`.
    func recent(limit: Int) async throws -> [ExpenseSnapshot]
}

extension CoreDataRepository: HomeStoring {}

/// The app's real stores.
struct LiveHomeStore: HomeStoring {
    let insights: LiveInsightsStore
    let expenses: any ExpenseRepository

    init(dependencies: AppDependencies) {
        insights = LiveInsightsStore(dependencies: dependencies)
        expenses = dependencies.repository
    }

    func query(_ query: ExpenseQuery) async throws -> [ExpenseSnapshot] { try await insights.query(query) }
    func categories() async throws -> [CategorySnapshot] { try await insights.categories() }
    func cards() async throws -> [CardSnapshot] { try await insights.cards() }
    func changes() -> AsyncStream<Void> { insights.changes() }
    func recent(limit: Int) async throws -> [ExpenseSnapshot] { try await expenses.recent(limit: limit) }
}
