#if DEBUG
import CoreData
import ExpenseCore
import Foundation

/// Cards for tests and UI-test fixtures. A card normally appears with its first captured payment,
/// and nothing in the app registers one by hand (requirement 24.1). This stores a card the way a
/// capture would (`CardRegistry.resolving`), without the payment, so a test can start from cards
/// alone. It does not exist in a Release build.
extension CoreDataRepository {
    @discardableResult
    func seedCard(walletName: String, displayName: String? = nil, colorToken: String = "blue",
                  at date: Date = Date()) async throws -> CardSnapshot {
        try await run { context in
            let cards = try Self.loadCards(context)
            guard let resolved = CardRegistry(cards: cards).resolving(walletName: walletName) else {
                throw RepositoryError.notFound
            }
            guard !cards.contains(where: { $0.id == resolved.card.id }) else { throw RepositoryError.alreadyExists }
            var card = resolved.card
            if let displayName { card.displayName = displayName }
            card.colorToken = colorToken
            RecordMapping.insert(card, in: context, now: date)
            return card
        }
    }
}
#endif
