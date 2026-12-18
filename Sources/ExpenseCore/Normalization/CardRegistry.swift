import Foundation

public enum CardRegistryError: Error, Equatable, Sendable {
    /// The Wallet name is empty after normalisation.
    case emptyWalletName
    /// Another card already uses an equivalent Wallet name (requirement 8.7).
    case duplicateWalletName(existing: UUID)
    case unknownCard
}

/// The cards known to the app, matched by their normalised Wallet name (requirement 8).
///
/// Two Wallet names match when they are equal after trimming, collapsing whitespace and
/// ignoring letter case and diacritics. The Wallet name is the matching key; renaming a card
/// only changes its display name.
public struct CardRegistry: Equatable, Sendable {
    public let cards: [CardSnapshot]

    public init(cards: [CardSnapshot] = []) {
        self.cards = cards
    }

    public func card(id: UUID) -> CardSnapshot? { cards.first { $0.id == id } }

    /// The card whose Wallet name matches, or nil.
    public func match(walletName: String) -> CardSnapshot? {
        let key = TextNormalizer.walletOrMerchant(walletName)
        guard !key.isEmpty else { return nil }
        return cards.first { $0.displayName.lowercased() == key }
    }

    /// Finds the card for a name Wallet reported, registering a new one when none matches
    /// (requirements 8.1 and 8.2). Returns nil for an empty name: the payment simply has no card.
    public func resolving(walletName: String, newID: UUID = UUID()) -> (registry: CardRegistry, card: CardSnapshot)? {
        if let existing = match(walletName: walletName) { return (self, existing) }
        let trimmed = TextNormalizer.collapseWhitespace(walletName)
        guard !trimmed.isEmpty else { return nil }
        let created = CardSnapshot(id: newID, walletName: trimmed)
        return (CardRegistry(cards: cards + [created]), created)
    }

    /// Registers a card the user entered by hand (requirement 8.6), rejecting duplicates.
    public func adding(walletName: String, displayName: String? = nil, colorToken: String = "blue",
                       id: UUID = UUID()) -> Result<CardRegistry, CardRegistryError> {
        let trimmed = TextNormalizer.collapseWhitespace(walletName)
        guard !trimmed.isEmpty else { return .failure(.emptyWalletName) }
        if let existing = match(walletName: trimmed) { return .failure(.duplicateWalletName(existing: existing.id)) }
        let created = CardSnapshot(id: id, walletName: trimmed, displayName: displayName, colorToken: colorToken)
        return .success(CardRegistry(cards: cards + [created]))
    }

    /// Changes the display name only; the matching key never changes (requirement 8.4).
    public func renaming(id: UUID, displayName: String) -> Result<CardRegistry, CardRegistryError> {
        guard let index = cards.firstIndex(where: { $0.id == id }) else { return .failure(.unknownCard) }
        var updated = cards
        updated[index].displayName = displayName
        return .success(CardRegistry(cards: updated))
    }

    public func recoloring(id: UUID, colorToken: String) -> Result<CardRegistry, CardRegistryError> {
        guard let index = cards.firstIndex(where: { $0.id == id }) else { return .failure(.unknownCard) }
        var updated = cards
        updated[index].colorToken = colorToken
        return .success(CardRegistry(cards: updated))
    }

    /// Changes the Wallet name the user matches on, refusing a name another card already uses.
    public func changingWalletName(id: UUID, to walletName: String) -> Result<CardRegistry, CardRegistryError> {
        guard let index = cards.firstIndex(where: { $0.id == id }) else { return .failure(.unknownCard) }
        let trimmed = TextNormalizer.collapseWhitespace(walletName)
        guard !trimmed.isEmpty else { return .failure(.emptyWalletName) }
        if let clash = match(walletName: trimmed), clash.id != id {
            return .failure(.duplicateWalletName(existing: clash.id))
        }
        var updated = cards
        updated[index].walletName = trimmed
        updated[index].normalizedWalletName = TextNormalizer.walletOrMerchant(trimmed)
        return .success(CardRegistry(cards: updated))
    }
}
