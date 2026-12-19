import ExpenseCore
import Foundation

/// What the category picker reads and writes. A narrow view of the app's stores so the model can be
/// tested against a real database or a stand-in, and so the picker cannot reach anything else.
protocol CategoryPickerStoring: Sendable {
    func expense(id: UUID) async throws -> ExpenseSnapshot?
    /// Every stored expense; the suggestion rule picks the matching categorised ones (requirement 10.7).
    func history() async throws -> [ExpenseSnapshot]
    func categories() async throws -> [CategorySnapshot]
    func cards() async throws -> [CardSnapshot]
    func quickSets() async throws -> QuickSetState
    /// Emits after any save to the store, so the picker follows edits made elsewhere (requirement 12.7).
    func changes() -> AsyncStream<Void>
    /// Files the payment under the category (requirement 10.4).
    func assign(categoryID: UUID, to expenseID: UUID, at date: Date) async throws
    /// Saves the amount or card the user supplied for the payment (requirements 10.2, 10.3, 10.15).
    func apply(_ edit: PendingPaymentEdit, to expenseID: UUID, at date: Date) async throws
    /// Deletes the payment and returns exactly what was stored, so Undo can restore it (requirement 10.12).
    func discard(id: UUID) async throws -> ExpenseSnapshot
}

/// Reads and writes expenses through the notifying repository, so assigning also removes the
/// notification and syncs the badge, and reads the catalog and change stream from the base store.
struct LiveCategoryPickerStore: CategoryPickerStoring {
    let expenses: any ExpenseRepository
    let catalog: any QuickSetStoring
    /// The app's real stores. Without a catalog the picker shows its failed state instead of crashing.
    init(dependencies: AppDependencies) {
        self.init(expenses: dependencies.repository, catalog: dependencies.quickSets ?? UnavailableQuickSetStore() as any QuickSetStoring)
    }
    init(expenses: any ExpenseRepository, catalog: any QuickSetStoring) {
        self.expenses = expenses
        self.catalog = catalog
    }

    func expense(id: UUID) async throws -> ExpenseSnapshot? { try await expenses.expense(id: id) }
    func history() async throws -> [ExpenseSnapshot] { try await expenses.query(ExpenseQuery()) }
    func categories() async throws -> [CategorySnapshot] { try await catalog.categories() }
    func cards() async throws -> [CardSnapshot] { try await catalog.cards() }
    func quickSets() async throws -> QuickSetState { try await catalog.quickSets() }
    func changes() -> AsyncStream<Void> { catalog.changes() }

    func assign(categoryID: UUID, to expenseID: UUID, at date: Date) async throws {
        try await expenses.assign(categoryID: categoryID, to: expenseID, at: date)
    }
    func apply(_ edit: PendingPaymentEdit, to expenseID: UUID, at date: Date) async throws {
        try await expenses.apply(edit, to: expenseID, at: date)
    }
    func discard(id: UUID) async throws -> ExpenseSnapshot { try await expenses.discard(id: id) }
}
