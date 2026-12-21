import Foundation

public enum CaptureSource: String, Hashable, Sendable, Codable, CaseIterable {
    /// Created by the "Log Apple Pay Payment" action.
    case automated
    /// Entered by the user inside the app.
    case manual
}

/// An immutable value copy of a stored expense. Persistence code converts to and from this.
public struct ExpenseSnapshot: Identifiable, Hashable, Sendable {
    public let id: UUID
    public var money: Money?
    public var rawAmountText: String?
    public var merchant: String?
    public var normalizedMerchant: String?
    public var walletLabel: String?
    public var paymentDate: Date
    public var createdAt: Date
    public var modifiedAt: Date
    public var categorizedAt: Date?
    public var source: CaptureSource
    public var cardID: UUID?
    public var categoryID: UUID?
    public var note: String?
    public var isPossibleDuplicate: Bool

    public init(
        id: UUID = UUID(),
        money: Money? = nil,
        rawAmountText: String? = nil,
        merchant: String? = nil,
        normalizedMerchant: String? = nil,
        walletLabel: String? = nil,
        paymentDate: Date,
        createdAt: Date? = nil,
        modifiedAt: Date? = nil,
        categorizedAt: Date? = nil,
        source: CaptureSource = .manual,
        cardID: UUID? = nil,
        categoryID: UUID? = nil,
        note: String? = nil,
        isPossibleDuplicate: Bool = false
    ) {
        self.id = id
        self.money = money
        self.rawAmountText = rawAmountText
        self.merchant = merchant
        self.normalizedMerchant = normalizedMerchant ?? merchant.map(TextNormalizer.walletOrMerchant)
        self.walletLabel = walletLabel
        self.paymentDate = paymentDate
        self.createdAt = createdAt ?? paymentDate
        self.modifiedAt = modifiedAt ?? paymentDate
        self.categorizedAt = categorizedAt
        self.source = source
        self.cardID = cardID
        self.categoryID = categoryID
        self.note = note
        self.isPossibleDuplicate = isPossibleDuplicate
    }

    /// A pending payment has no category yet (glossary: Pending_Payment).
    public var isPending: Bool { categoryID == nil }
}

/// A Wallet card name that links payments to a card, with its matching key (requirement 24.1).
public struct CardAlias: Hashable, Sendable {
    /// The name as Wallet sent it, with whitespace collapsed.
    public let walletName: String
    /// `TextNormalizer.walletOrMerchant(walletName)`: the key two names are compared by.
    public let normalized: String

    public init(walletName: String) {
        self.walletName = TextNormalizer.collapseWhitespace(walletName)
        self.normalized = TextNormalizer.walletOrMerchant(walletName)
    }

    /// Restores an alias whose stored key is authoritative.
    public init(walletName: String, normalized: String) {
        self.walletName = walletName
        self.normalized = normalized
    }
}

public struct CardSnapshot: Identifiable, Hashable, Sendable {
    public let id: UUID
    /// Never empty. The first alias is the name that created the card; a merge appends the rest.
    public var aliases: [CardAlias]
    public var displayName: String
    public var colorToken: String

    public init(id: UUID = UUID(), alias: CardAlias, additionalAliases: [CardAlias] = [],
                displayName: String? = nil, colorToken: String = "blue") {
        self.id = id
        self.aliases = [alias] + additionalAliases
        self.displayName = displayName ?? alias.walletName
        self.colorToken = colorToken
    }

    public init(id: UUID = UUID(), walletName: String, displayName: String? = nil, colorToken: String = "blue") {
        self.init(id: id, alias: CardAlias(walletName: walletName), displayName: displayName, colorToken: colorToken)
    }

    /// The Wallet name that created the card (its first alias).
    public var walletName: String { aliases[0].walletName }

    /// The first alias's matching key. Settable only so the persistence layer can restore a stored
    /// key until it stores aliases (task 13.8).
    public var normalizedWalletName: String {
        get { aliases[0].normalized }
        set { aliases[0] = CardAlias(walletName: aliases[0].walletName, normalized: newValue) }
    }
}

public struct CategorySnapshot: Identifiable, Hashable, Sendable {
    public let id: UUID
    /// Stable key for built-in categories; nil for user-created ones.
    public var builtInKey: String?
    public var name: String
    public var symbolName: String
    public var colorToken: String
    public var isArchived: Bool

    public init(id: UUID = UUID(), builtInKey: String? = nil, name: String, symbolName: String,
                colorToken: String, isArchived: Bool = false) {
        self.id = id
        self.builtInKey = builtInKey
        self.name = name
        self.symbolName = symbolName
        self.colorToken = colorToken
        self.isArchived = isArchived
    }

    public var isActive: Bool { !isArchived }
}
