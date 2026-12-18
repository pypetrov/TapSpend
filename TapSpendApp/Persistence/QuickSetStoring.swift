import ExpenseCore
import Foundation

/// The categories, cards and quick sets the quick-category screens need. A narrow view of the
/// repository so they can be tested without a database; `CoreDataRepository` is the real implementation.
protocol QuickSetStoring: Sendable {
    func categories() async throws -> [CategorySnapshot]
    func cards() async throws -> [CardSnapshot]
    func quickSets() async throws -> QuickSetState
    /// Emits after any save to the store, so screens can reload (requirement 12.7).
    func changes() -> AsyncStream<Void>
    /// Applies one command through `QuickSetPolicy`; a rejected command changes nothing.
    @discardableResult
    func applyQuickSet(_ command: QuickSetCommand, at date: Date) async throws -> QuickSetState
}

extension CoreDataRepository: QuickSetStoring {}

/// Stands in when the app was assembled without a catalog, so onboarding shows its retry state
/// instead of crashing. The live app always provides a real store.
struct UnavailableQuickSetStore: QuickSetStoring {
    func categories() async throws -> [CategorySnapshot] { throw PersistenceError.storeUnavailable("no catalog") }
    func cards() async throws -> [CardSnapshot] { throw PersistenceError.storeUnavailable("no catalog") }
    func quickSets() async throws -> QuickSetState { throw PersistenceError.storeUnavailable("no catalog") }
    func changes() -> AsyncStream<Void> { AsyncStream { $0.finish() } }
    func applyQuickSet(_ command: QuickSetCommand, at date: Date) async throws -> QuickSetState {
        throw PersistenceError.storeUnavailable("no catalog")
    }
}
