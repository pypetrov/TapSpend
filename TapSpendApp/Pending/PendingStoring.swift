import ExpenseCore
import Foundation
/// What the pending views read: the payments waiting for a category and a signal when the store
/// changes. A narrow view of the app's stores so the model can run on a real database or a stand-in.
protocol PendingStoring: Sendable {
    /// Pending payments, oldest first (requirement 11.2).
    func pending() async throws -> [ExpenseSnapshot]
    /// The registered cards, which name the card on each payment.
    func cards() async throws -> [CardSnapshot]
    /// Emits after any save to the store, so the pending views follow payments captured or filed elsewhere (requirement 12.7).
    func changes() -> AsyncStream<Void>
}
/// Reads pending payments through the app's repository, and cards and the change stream from the base store.
struct LivePendingStore: PendingStoring {
    let expenses: any ExpenseRepository
    let catalog: any QuickSetStoring
    /// The app's real stores. Without a catalog the stream ends at once and the view shows what the first read found.
    init(dependencies: AppDependencies) {
        self.init(expenses: dependencies.repository, catalog: dependencies.quickSets ?? UnavailableQuickSetStore() as any QuickSetStoring)
    }
    init(expenses: any ExpenseRepository, catalog: any QuickSetStoring) {
        self.expenses = expenses
        self.catalog = catalog
    }
    func pending() async throws -> [ExpenseSnapshot] { try await expenses.pending() }
    func cards() async throws -> [CardSnapshot] { try await catalog.cards() }
    func changes() -> AsyncStream<Void> { catalog.changes() }
}
