import CoreData

/// The Core Data schema, defined in code so there is no model file to keep in sync with the
/// `ExpenseCore` value types. Records hold plain values and foreign keys are UUIDs rather than
/// relationships; the rest of the app only ever sees immutable `ExpenseCore` snapshots.
///
/// Every shipped version stays buildable, because `StoreMigrator` needs the source model to
/// migrate a store file written by an older build. A version only ever adds to the one before it.
enum PersistenceModel {
    enum Version: Int, CaseIterable {
        /// Expenses, categories, cards and quick sets.
        case v1 = 1
        /// Adds `CardAliasRecord`: a card owns one or more Wallet names (requirement 24).
        case v2
    }
    /// The version the app reads and writes.
    static let currentVersion = Version.v2
    enum Entity {
        static let expense = "ExpenseRecord"
        static let category = "CategoryRecord"
        static let card = "CardRecord"
        static let quickSet = "QuickSetRecord"
        static let quickSetEntry = "QuickSetEntryRecord"
        static let cardAlias = "CardAliasRecord"
    }

    static func makeModel(version: Version = currentVersion) -> NSManagedObjectModel {
        let model = NSManagedObjectModel()
        var entities = [expense(), category(), card(), quickSet(), quickSetEntry()]
        if version.rawValue >= Version.v2.rawValue { entities.append(cardAlias()) }
        model.entities = entities
        return model
    }

    // MARK: - Entities

    private static func expense() -> NSEntityDescription {
        entity(
            Entity.expense,
            attributes: [
                attribute("id", .UUIDAttributeType),
                // Canonical decimal text (never a floating-point number) and its currency; both or neither.
                attribute("amountCanonical", .stringAttributeType, optional: true),
                attribute("currencyCode", .stringAttributeType, optional: true),
                attribute("rawAmountText", .stringAttributeType, optional: true),
                attribute("merchant", .stringAttributeType, optional: true),
                attribute("normalizedMerchant", .stringAttributeType, optional: true),
                attribute("walletLabel", .stringAttributeType, optional: true),
                attribute("paymentDate", .dateAttributeType),
                attribute("createdAt", .dateAttributeType),
                attribute("modifiedAt", .dateAttributeType),
                attribute("categorizedAt", .dateAttributeType, optional: true),
                attribute("source", .stringAttributeType),
                attribute("cardID", .UUIDAttributeType, optional: true),
                attribute("categoryID", .UUIDAttributeType, optional: true),
                attribute("note", .stringAttributeType, optional: true),
                attribute("possibleDuplicate", .booleanAttributeType, defaultValue: false),
            ],
            unique: [["id"]],
            indexed: ["paymentDate", "categoryID", "cardID", "normalizedMerchant"]
        )
    }

    private static func category() -> NSEntityDescription {
        entity(
            Entity.category,
            attributes: [
                attribute("id", .UUIDAttributeType),
                attribute("builtInKey", .stringAttributeType, optional: true),
                attribute("name", .stringAttributeType),
                attribute("symbolName", .stringAttributeType),
                attribute("colorToken", .stringAttributeType),
                attribute("isArchived", .booleanAttributeType, defaultValue: false),
                attribute("createdAt", .dateAttributeType),
                attribute("modifiedAt", .dateAttributeType),
            ],
            unique: [["id"]],
            indexed: []
        )
    }

    private static func card() -> NSEntityDescription {
        entity(
            Entity.card,
            attributes: [
                attribute("id", .UUIDAttributeType),
                attribute("walletName", .stringAttributeType),
                attribute("normalizedWalletName", .stringAttributeType),
                attribute("displayName", .stringAttributeType),
                attribute("colorToken", .stringAttributeType),
                attribute("createdAt", .dateAttributeType),
                attribute("modifiedAt", .dateAttributeType),
            ],
            unique: [["id"], ["normalizedWalletName"]],
            indexed: []
        )
    }

    /// One Wallet name of a card. Matching a payment to a card reads only these records; the card's
    /// own `walletName` columns just remember the name that created it.
    private static func cardAlias() -> NSEntityDescription {
        entity(
            Entity.cardAlias,
            attributes: [
                attribute("id", .UUIDAttributeType),
                attribute("cardID", .UUIDAttributeType),
                attribute("walletName", .stringAttributeType),
                // The matching key. Unique across all cards, so a name can belong to only one card.
                attribute("normalizedWalletName", .stringAttributeType),
                attribute("createdAt", .dateAttributeType),
            ],
            unique: [["id"], ["normalizedWalletName"]],
            indexed: ["cardID"]
        )
    }
    private static func quickSet() -> NSEntityDescription {
        entity(
            Entity.quickSet,
            attributes: [
                attribute("id", .UUIDAttributeType),
                // nil for the default set; the card's identifier for a per-card override.
                attribute("cardID", .UUIDAttributeType, optional: true),
                attribute("createdAt", .dateAttributeType),
                attribute("modifiedAt", .dateAttributeType),
            ],
            unique: [["id"]],
            indexed: ["cardID"]
        )
    }

    private static func quickSetEntry() -> NSEntityDescription {
        entity(
            Entity.quickSetEntry,
            attributes: [
                attribute("id", .UUIDAttributeType),
                attribute("setID", .UUIDAttributeType),
                attribute("categoryID", .UUIDAttributeType),
                attribute("position", .integer32AttributeType, defaultValue: 0),
                attribute("modifiedAt", .dateAttributeType),
            ],
            unique: [["id"]],
            indexed: ["setID"]
        )
    }

    // MARK: - Builders

    private static func attribute(_ name: String, _ type: NSAttributeType, optional: Bool = false,
                                  defaultValue: Any? = nil) -> NSAttributeDescription {
        let description = NSAttributeDescription()
        description.name = name
        description.attributeType = type
        description.isOptional = optional
        description.defaultValue = defaultValue
        return description
    }

    private static func entity(_ name: String, attributes: [NSAttributeDescription],
                               unique: [[String]], indexed: [String]) -> NSEntityDescription {
        let description = NSEntityDescription()
        description.name = name
        description.managedObjectClassName = NSStringFromClass(NSManagedObject.self)
        description.properties = attributes
        description.uniquenessConstraints = unique
        description.indexes = indexed.map { property in
            let attribute = attributes.first { $0.name == property }!
            return NSFetchIndexDescription(
                name: "\(name)_\(property)",
                elements: [NSFetchIndexElementDescription(property: attribute, collationType: .binary)]
            )
        }
        return description
    }
}
