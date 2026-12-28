import Foundation

/// Writes and reads Backup_Files: UTF-8 JSON with sorted keys, exact dates and canonical amounts (36.3). Reading validates the whole file before it returns anything, so a restore never starts on a
/// file that would fail halfway (36.4).
public struct BackupCodec: Sendable {
    public init() {}

    public func encode(_ document: BackupDocument) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(date.timeIntervalSinceReferenceDate)
        }
        return try encoder.encode(BackupFile(document))
    }

    public func decodeAndValidate(_ data: Data) -> Result<BackupDocument, BackupIssue> {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            Date(timeIntervalSinceReferenceDate: try decoder.singleValueContainer().decode(Double.self))
        }
        // The version first, so a newer file is reported as such even if its records changed shape (36.6).
        guard let header = try? decoder.decode(BackupHeader.self, from: data), header.formatVersion >= 1 else {
            return .failure(.unreadable)
        }
        guard header.formatVersion <= BackupDocument.currentVersion else {
            return .failure(.newerVersion(header.formatVersion))
        }
        guard let file = try? decoder.decode(BackupFile.self, from: data) else { return .failure(.unreadable) }
        return file.document().flatMap(Self.validate)
    }

    // Dates are the seconds since 2001 that `Date` itself holds, written as the shortest JSON number that reads
    // back to the same `Double`. ISO 8601 text with milliseconds lost up to 1 ms on most dates, and seconds since
    // 1970 rounded when 978,307,200 was added, so neither restored exactly what was stored (36.11).

    /// The checks of 36.4, on decoded values.
    static func validate(_ document: BackupDocument) -> Result<BackupDocument, BackupIssue> {
        var seen = Set<UUID>()
        let ids = document.categories.map(\.id) + document.cards.map(\.id) + document.expenses.map(\.id)
        for id in ids where !seen.insert(id).inserted { return .failure(.duplicateID(id)) }

        let categoryIDs = Set(document.categories.map(\.id))
        let cardIDs = Set(document.cards.map(\.id))
        for key in CategoryCatalog.builtIn.compactMap(\.builtInKey)
        where !document.categories.contains(where: { $0.builtInKey == key }) {
            return .failure(.missingBuiltIn(key))
        }
        var aliases = Set<String>()
        for alias in document.cards.flatMap(\.aliases) where !aliases.insert(alias.normalized).inserted {
            return .failure(.duplicateAlias(alias.normalized))
        }
        for expense in document.expenses {
            if let money = expense.money, money.amount <= 0 { return .failure(.invalidAmount(expense.id)) }
            if let category = expense.categoryID, !categoryIDs.contains(category) {
                return .failure(.missingCategory(category))
            }
            if let card = expense.cardID, !cardIDs.contains(card) { return .failure(.missingCard(card)) }
        }
        let quickIDs = document.quickSets.defaultCategoryIDs + document.quickSets.cardCategoryIDs.values.flatMap { $0 }
        if let missing = quickIDs.first(where: { !categoryIDs.contains($0) }) { return .failure(.missingCategory(missing)) }
        if let missing = document.quickSets.cardCategoryIDs.keys.sorted(by: { $0.uuidString < $1.uuidString })
            .first(where: { !cardIDs.contains($0) }) {
            return .failure(.missingCard(missing))
        }
        let active = Set(document.categories.filter(\.isActive).map(\.id))
        guard QuickSetPolicy().isValid(document.quickSets, activeCategoryIDs: active) else {
            return .failure(.invalidQuickSet)
        }
        return .success(document)
    }
}

// MARK: - Format version 1

private struct BackupHeader: Decodable {
    let formatVersion: Int
}

private struct BackupFile: Codable {
    var formatVersion: Int
    var createdAt: Date
    var appVersion: String
    var categories: [Category]
    var cards: [Card]
    var quickSets: QuickSets
    var expenses: [Expense]

    struct Category: Codable {
        var id: UUID
        var builtInKey: String?
        var name: String
        var symbolName: String
        var colorToken: String
        var isArchived: Bool
    }
    struct Alias: Codable {
        var walletName: String
        var normalized: String
    }
    struct Card: Codable {
        var id: UUID
        var displayName: String
        var colorToken: String
        var aliases: [Alias]
    }
    struct CardSet: Codable {
        var cardID: UUID
        var categoryIDs: [UUID]
    }
    struct QuickSets: Codable {
        var defaultCategoryIDs: [UUID]
        /// Sorted by card, so the same data always writes the same file.
        var cardSets: [CardSet]
    }
    struct Expense: Codable {
        var id: UUID
        /// Canonical decimal text (`DecimalCodec`), never a JSON number, so no binary floating point is involved.
        var amount: String?
        var currency: String?
        var rawAmountText: String?
        var merchant: String?
        var normalizedMerchant: String?
        var walletLabel: String?
        var paymentDate: Date
        var createdAt: Date
        var modifiedAt: Date
        var categorizedAt: Date?
        var source: String
        var cardID: UUID?
        var categoryID: UUID?
        var note: String?
        var isPossibleDuplicate: Bool
    }

    init(_ document: BackupDocument) {
        formatVersion = document.formatVersion
        createdAt = document.createdAt
        appVersion = document.appVersion
        categories = document.categories.map {
            Category(id: $0.id, builtInKey: $0.builtInKey, name: $0.name, symbolName: $0.symbolName,
                     colorToken: $0.colorToken, isArchived: $0.isArchived)
        }
        cards = document.cards.map { card in
            Card(id: card.id, displayName: card.displayName, colorToken: card.colorToken,
                 aliases: card.aliases.map { Alias(walletName: $0.walletName, normalized: $0.normalized) })
        }
        quickSets = QuickSets(
            defaultCategoryIDs: document.quickSets.defaultCategoryIDs,
            cardSets: document.quickSets.cardCategoryIDs
                .map { CardSet(cardID: $0.key, categoryIDs: $0.value) }
                .sorted { $0.cardID.uuidString < $1.cardID.uuidString })
        expenses = document.expenses.map { expense in
            Expense(
                id: expense.id, amount: expense.money.map { DecimalCodec.encode($0.amount) },
                currency: expense.money?.currency.rawValue, rawAmountText: expense.rawAmountText,
                merchant: expense.merchant, normalizedMerchant: expense.normalizedMerchant,
                walletLabel: expense.walletLabel, paymentDate: expense.paymentDate, createdAt: expense.createdAt,
                modifiedAt: expense.modifiedAt, categorizedAt: expense.categorizedAt, source: expense.source.rawValue,
                cardID: expense.cardID, categoryID: expense.categoryID, note: expense.note,
                isPossibleDuplicate: expense.isPossibleDuplicate)
        }
    }

    /// The domain values, or the first record that cannot be one.
    func document() -> Result<BackupDocument, BackupIssue> {
        var builtCards: [CardSnapshot] = []
        for card in cards {
            guard let first = card.aliases.first else { return .failure(.cardWithoutAlias(card.id)) }
            builtCards.append(CardSnapshot(
                id: card.id,
                alias: CardAlias(walletName: first.walletName, normalized: first.normalized),
                additionalAliases: card.aliases.dropFirst().map { CardAlias(walletName: $0.walletName, normalized: $0.normalized) },
                displayName: card.displayName, colorToken: card.colorToken))
        }
        var builtExpenses: [ExpenseSnapshot] = []
        for expense in expenses {
            guard let source = CaptureSource(rawValue: expense.source) else { return .failure(.unreadable) }
            let money: Money?
            switch (expense.amount, expense.currency) {
            case (nil, nil):
                money = nil
            case let (text?, code?):
                // Canonical text only: "12.50" or "1e3" would mean a file not written by TapSpend (36.4).
                guard let amount = DecimalCodec.decode(text), DecimalCodec.encode(amount) == text,
                      let currency = CurrencyCode(rawValue: code) else { return .failure(.invalidAmount(expense.id)) }
                money = Money(amount: amount, currency: currency)
            default:
                return .failure(.invalidAmount(expense.id))
            }
            builtExpenses.append(ExpenseSnapshot(
                id: expense.id, money: money, rawAmountText: expense.rawAmountText, merchant: expense.merchant,
                normalizedMerchant: expense.normalizedMerchant, walletLabel: expense.walletLabel,
                paymentDate: expense.paymentDate, createdAt: expense.createdAt, modifiedAt: expense.modifiedAt,
                categorizedAt: expense.categorizedAt, source: source, cardID: expense.cardID,
                categoryID: expense.categoryID, note: expense.note, isPossibleDuplicate: expense.isPossibleDuplicate))
        }
        var cardSets: [UUID: [UUID]] = [:]
        for set in quickSets.cardSets {
            guard cardSets.updateValue(set.categoryIDs, forKey: set.cardID) == nil else { return .failure(.invalidQuickSet) }
        }
        return .success(BackupDocument(
            formatVersion: formatVersion, createdAt: createdAt, appVersion: appVersion,
            categories: categories.map {
                CategorySnapshot(id: $0.id, builtInKey: $0.builtInKey, name: $0.name, symbolName: $0.symbolName,
                                 colorToken: $0.colorToken, isArchived: $0.isArchived)
            },
            cards: builtCards,
            quickSets: QuickSetState(defaultCategoryIDs: quickSets.defaultCategoryIDs, cardCategoryIDs: cardSets),
            expenses: builtExpenses))
    }
}
