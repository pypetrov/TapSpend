import ExpenseCore
import Foundation
/// What the expense form reads and writes. A narrow view of the app's stores so the model can be
/// tested against a real database or a stand-in, and so the form cannot reach anything else.
protocol ExpenseFormStoring: Sendable {
    func expense(id: UUID) async throws -> ExpenseSnapshot?
    func categories() async throws -> [CategorySnapshot]
    func cards() async throws -> [CardSnapshot]
    /// Emits after any save to the store, so the category and card lists follow edits made elsewhere (requirement 12.7).
    func changes() -> AsyncStream<Void>
    func saveManual(_ draft: ExpenseDraft, at date: Date) async throws -> ExpenseSnapshot
    func update(_ draft: ExpenseDraft, at date: Date) async throws -> ExpenseSnapshot
    func delete(id: UUID) async throws
}
/// Writes expenses through the notifying repository, so changing or deleting a pending payment also
/// removes its notification and syncs the badge, and reads the catalog and change stream from the base store.
struct LiveExpenseFormStore: ExpenseFormStoring {
    let expenses: any ExpenseRepository
    let catalog: any QuickSetStoring
    /// The app's real stores. Without a catalog the form shows its failed state instead of crashing.
    init(dependencies: AppDependencies) {
        self.init(expenses: dependencies.repository, catalog: dependencies.quickSets ?? UnavailableQuickSetStore() as any QuickSetStoring)
    }
    init(expenses: any ExpenseRepository, catalog: any QuickSetStoring) {
        self.expenses = expenses
        self.catalog = catalog
    }
    func expense(id: UUID) async throws -> ExpenseSnapshot? { try await expenses.expense(id: id) }
    func categories() async throws -> [CategorySnapshot] { try await catalog.categories() }
    func cards() async throws -> [CardSnapshot] { try await catalog.cards() }
    func changes() -> AsyncStream<Void> { catalog.changes() }
    func saveManual(_ draft: ExpenseDraft, at date: Date) async throws -> ExpenseSnapshot {
        try await expenses.saveManual(draft, at: date)
    }
    func update(_ draft: ExpenseDraft, at date: Date) async throws -> ExpenseSnapshot {
        try await expenses.update(draft, at: date)
    }
    func delete(id: UUID) async throws { try await expenses.delete(id: id) }
}
