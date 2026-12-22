import ExpenseCore
import Foundation

/// What the card screens need from the store. A narrow view of the repository so the view models
/// can be tested without a database; `CoreDataRepository` is the real implementation and applies
/// the `ExpenseCore` card rules (matching, merging) in one transaction per call.
protocol CardManaging: Sendable {
    func cards() async throws -> [CardSnapshot]
    /// The number of payments of each card, from one grouped query. A card without payments is absent.
    func cardPaymentCounts() async throws -> [UUID: Int]
    /// Changes only the display name; the Wallet name used for matching never changes (requirement 8.4).
    func renameCard(id: UUID, displayName: String, at date: Date) async throws
    func recolorCard(id: UUID, colorToken: String, at date: Date) async throws
    /// Moves a card's payments, Wallet names and quick set to another card and deletes it, in one
    /// transaction (requirement 24). Throws `RepositoryError.card(.sameCard)` or `.card(.unknownCard)`.
    func mergeCard(_ sourceID: UUID, into targetID: UUID, at date: Date) async throws
    /// Emits after any save to the store, so screens can reload (requirements 8.5 and 12.7).
    func changes() -> AsyncStream<Void>
}

extension CoreDataRepository: CardManaging {}
