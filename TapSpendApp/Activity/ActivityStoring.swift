import ExpenseCore
import Foundation

/// What the Activity tab reads and writes: the expenses of a period with their categories and cards,
/// the commands behind its swipe actions, and a signal when the store changes. A narrow view of the
/// app's stores so the model can run on a real database or a stand-in.
protocol ActivityStoring: InsightsStoring {
    /// Files a payment under a category, the one command the picker and the editor use too (requirement 27.11).
    func assign(categoryID: UUID, to expenseID: UUID, at date: Date) async throws
    /// Deletes one payment after the user confirmed (requirement 25.2).
    func deleteExpense(id: UUID) async throws
}

extension CoreDataRepository: ActivityStoring {
    func deleteExpense(id: UUID) async throws { _ = try await deleteExpenses(ids: [id]) }
}

/// The app's real stores. Assigning goes through the notifying repository and deleting through the
/// destructive-action coordinator, so a pending payment's notification and the badge follow (requirement 25.14).
struct LiveActivityStore: ActivityStoring {
    let insights: LiveInsightsStore
    let expenses: any ExpenseRepository
    let coordinator: DestructiveActionCoordinator?

    init(dependencies: AppDependencies) {
        insights = LiveInsightsStore(dependencies: dependencies)
        expenses = dependencies.repository
        coordinator = dependencies.destructive
    }

    func query(_ query: ExpenseQuery) async throws -> [ExpenseSnapshot] { try await insights.query(query) }
    func categories() async throws -> [CategorySnapshot] { try await insights.categories() }
    func cards() async throws -> [CardSnapshot] { try await insights.cards() }
    func changes() -> AsyncStream<Void> { insights.changes() }

    func assign(categoryID: UUID, to expenseID: UUID, at date: Date) async throws {
        try await expenses.assign(categoryID: categoryID, to: expenseID, at: date)
    }

    func deleteExpense(id: UUID) async throws {
        if let coordinator {
            try await coordinator.deleteExpenses(ids: [id])
        } else {
            try await expenses.delete(id: id)
        }
    }
}
