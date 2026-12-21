import Foundation

public enum CardRegistryError: Error, Equatable, Sendable {
    /// The Wallet name is empty after normalisation.
    case emptyWalletName
    /// Another card already uses an equivalent Wallet name (requirement 8.7).
    case duplicateWalletName(existing: UUID)
    case unknownCard
    /// A card cannot be merged into itself (requirement 24.7).
    case sameCard
}

/// The outcome of merging one card into another (requirement 24).
public struct CardMergePlan: Equatable, Sendable {
    /// The registry with the source removed and the target owning every alias.
    public let registry: CardRegistry
    public let sourceID: UUID
    public let targetID: UUID
    /// True when the target has no card quick set, so the source's quick set moves to it.
    /// Otherwise the source's quick set is deleted.
    public let movesQuickSet: Bool
}

/// The cards known to the app, matched by their aliases (requirements 8 and 24).
///
/// Two Wallet names match when they are equal after trimming, collapsing whitespace and
/// ignoring letter case and diacritics. A card matches a name when any of its aliases does, and
/// each normalised alias belongs to exactly one card. Renaming a card only changes its display name.
public struct CardRegistry: Equatable, Sendable {
    public let cards: [CardSnapshot]

    public init(cards: [CardSnapshot] = []) {
        self.cards = cards
    }

    public func card(id: UUID) -> CardSnapshot? { cards.first { $0.id == id } }

    /// True when no normalised alias appears twice, on one card or across cards.
    public var hasUniqueAliases: Bool {
        let keys = cards.flatMap { $0.aliases.map(\.normalized) }
        return Set(keys).count == keys.count
    }

    /// The card with an alias that matches the Wallet name, or nil.
    public func match(walletName: String) -> CardSnapshot? {
        let key = TextNormalizer.walletOrMerchant(walletName)
        guard !key.isEmpty else { return nil }
        return cards.first { card in card.aliases.contains { $0.normalized == key } }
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
    @available(*, deprecated, message: "superseded by 24.4; removed in 13.9")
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
    /// Replaces the card's first alias.
    @available(*, deprecated, message: "superseded by 24.4; removed in 13.9")
    public func changingWalletName(id: UUID, to walletName: String) -> Result<CardRegistry, CardRegistryError> {
        guard let index = cards.firstIndex(where: { $0.id == id }) else { return .failure(.unknownCard) }
        let trimmed = TextNormalizer.collapseWhitespace(walletName)
        guard !trimmed.isEmpty else { return .failure(.emptyWalletName) }
        if let clash = match(walletName: trimmed), clash.id != id {
            return .failure(.duplicateWalletName(existing: clash.id))
        }
        var updated = cards
        updated[index].aliases[0] = CardAlias(walletName: trimmed)
        return .success(CardRegistry(cards: updated))
    }

    /// Merges the source card into the target: the target keeps its display name and colour and
    /// gains the source's aliases, and the source is removed (requirements 24.7 to 24.10).
    public func merging(_ sourceID: UUID, into targetID: UUID,
                        targetHasQuickSet: Bool) -> Result<CardMergePlan, CardRegistryError> {
        guard let source = card(id: sourceID), card(id: targetID) != nil else {
            return .failure(.unknownCard)
        }
        guard sourceID != targetID else { return .failure(.sameCard) }
        var merged = cards.filter { $0.id != sourceID }
        guard let targetIndex = merged.firstIndex(where: { $0.id == targetID }) else { return .failure(.unknownCard) }
        merged[targetIndex].aliases += source.aliases
        return .success(CardMergePlan(registry: CardRegistry(cards: merged), sourceID: sourceID,
                                      targetID: targetID, movesQuickSet: !targetHasQuickSet))
    }

    /// Removes a card and its aliases; a later payment with one of its names creates a new card.
    public func removing(_ id: UUID) -> Result<CardRegistry, CardRegistryError> {
        guard card(id: id) != nil else { return .failure(.unknownCard) }
        return .success(CardRegistry(cards: cards.filter { $0.id != id }))
    }
}
