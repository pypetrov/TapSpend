import ExpenseCore
import Foundation

/// What the category screens need from the store. A narrow view of the repository so the view
/// models can be tested without a database; `CoreDataRepository` is the real implementation and
/// applies the `ExpenseCore` rules (names, archive protection) in one transaction per call.
protocol CategoryManaging: Sendable {
    func categories() async throws -> [CategorySnapshot]
    @discardableResult
    func addCategory(name: String, symbolName: String, colorToken: String, at date: Date) async throws -> CategorySnapshot
    func renameCategory(id: UUID, to name: String, at date: Date) async throws
    func restyleCategory(id: UUID, symbolName: String, colorToken: String, at date: Date) async throws
    func archiveCategory(id: UUID, at date: Date) async throws
    func restoreCategory(id: UUID, at date: Date) async throws
    /// Emits after any save to the store, so screens can reload (requirements 2.5 and 12.7).
    func changes() -> AsyncStream<Void>
}

extension CoreDataRepository: CategoryManaging {}
