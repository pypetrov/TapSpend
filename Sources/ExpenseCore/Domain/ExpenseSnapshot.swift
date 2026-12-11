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

public struct CardSnapshot: Identifiable, Hashable, Sendable {
    public let id: UUID
    /// The Card or Pass name exactly as Wallet reported it.
    public var walletName: String
    /// Canonical matching key derived from `walletName`; never changed by renaming.
    public var normalizedWalletName: String
    public var displayName: String
    public var colorToken: String

    public init(id: UUID = UUID(), walletName: String, displayName: String? = nil, colorToken: String = "blue") {
        self.id = id
        self.walletName = walletName
        self.normalizedWalletName = TextNormalizer.walletOrMerchant(walletName)
        self.displayName = displayName ?? walletName
        self.colorToken = colorToken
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
