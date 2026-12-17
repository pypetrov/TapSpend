import ExpenseCore
import Foundation

/// The categories and default quick set a screen needs. A narrow view of the repository so
/// onboarding can be tested without a database; `CoreDataRepository` is the real implementation.
protocol QuickSetStoring: Sendable {
    func categories() async throws -> [CategorySnapshot]
    func quickSets() async throws -> QuickSetState
    /// Applies one command through `QuickSetPolicy`; a rejected command changes nothing.
    @discardableResult
    func applyQuickSet(_ command: QuickSetCommand, at date: Date) async throws -> QuickSetState
}

extension CoreDataRepository: QuickSetStoring {}

/// Stands in when the app was assembled without a catalog, so onboarding shows its retry state
/// instead of crashing. The live app always provides a real store.
struct UnavailableQuickSetStore: QuickSetStoring {
    func categories() async throws -> [CategorySnapshot] { throw PersistenceError.storeUnavailable("no catalog") }
    func quickSets() async throws -> QuickSetState { throw PersistenceError.storeUnavailable("no catalog") }
    func applyQuickSet(_ command: QuickSetCommand, at date: Date) async throws -> QuickSetState {
        throw PersistenceError.storeUnavailable("no catalog")
    }
}
