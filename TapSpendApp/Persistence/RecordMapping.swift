import CoreData
import ExpenseCore
import Foundation

/// Conversions between stored records and the immutable `ExpenseCore` values the app works with.
enum RecordMapping {
    // MARK: Expenses

    static func expense(from record: NSManagedObject) -> ExpenseSnapshot? {
        guard let id = record.uuid("id"), let paymentDate = record.date("paymentDate") else { return nil }
        var money: Money?
        if let text = record.string("amountCanonical"), let code = record.string("currencyCode"),
           let amount = DecimalCodec.decode(text), let currency = CurrencyCode(rawValue: code) {
            money = Money(amount: amount, currency: currency)
        }
        return ExpenseSnapshot(
            id: id,
            money: money,
            rawAmountText: record.string("rawAmountText"),
            merchant: record.string("merchant"),
            normalizedMerchant: record.string("normalizedMerchant"),
            walletLabel: record.string("walletLabel"),
            paymentDate: paymentDate,
            createdAt: record.date("createdAt"),
            modifiedAt: record.date("modifiedAt"),
            categorizedAt: record.date("categorizedAt"),
            source: CaptureSource(rawValue: record.string("source") ?? "") ?? .manual,
            cardID: record.uuid("cardID"),
            categoryID: record.uuid("categoryID"),
            note: record.string("note"),
            isPossibleDuplicate: record.bool("possibleDuplicate")
        )
    }

    static func write(_ expense: ExpenseSnapshot, to record: NSManagedObject) {
        record.setValue(expense.id, forKey: "id")
        record.setValue(expense.money.map { DecimalCodec.encode($0.amount) }, forKey: "amountCanonical")
        record.setValue(expense.money?.currency.rawValue, forKey: "currencyCode")
        record.setValue(expense.rawAmountText, forKey: "rawAmountText")
        record.setValue(expense.merchant, forKey: "merchant")
        record.setValue(expense.normalizedMerchant, forKey: "normalizedMerchant")
        record.setValue(expense.walletLabel, forKey: "walletLabel")
        record.setValue(expense.paymentDate, forKey: "paymentDate")
        record.setValue(expense.createdAt, forKey: "createdAt")
        record.setValue(expense.modifiedAt, forKey: "modifiedAt")
        record.setValue(expense.categorizedAt, forKey: "categorizedAt")
        record.setValue(expense.source.rawValue, forKey: "source")
        record.setValue(expense.cardID, forKey: "cardID")
        record.setValue(expense.categoryID, forKey: "categoryID")
        record.setValue(expense.note, forKey: "note")
        record.setValue(expense.isPossibleDuplicate, forKey: "possibleDuplicate")
    }

    // MARK: Categories

    static func category(from record: NSManagedObject) -> CategorySnapshot? {
        guard let id = record.uuid("id"), let name = record.string("name") else { return nil }
        return CategorySnapshot(
            id: id, builtInKey: record.string("builtInKey"), name: name,
            symbolName: record.string("symbolName") ?? "questionmark",
            colorToken: record.string("colorToken") ?? "gray",
            isArchived: record.bool("isArchived")
        )
    }

    // MARK: Cards
    /// Every card, each with all its aliases. The alias records are the source of truth for
    /// matching; the card record's own `walletName` columns only remember the name that created it.
    static func cards(from cardRecords: [NSManagedObject], aliasRecords: [NSManagedObject]) -> [CardSnapshot] {
        let aliasesByCard = Dictionary(grouping: aliasRecords) { $0.uuid("cardID") }
        return cardRecords.compactMap { record in
            card(from: record, aliasRecords: record.uuid("id").flatMap { aliasesByCard[$0] } ?? [])
        }
    }
    /// A card with the given alias records, ordered by creation time and then identifier, so the
    /// order is the same on every read. The alias that created the card stays first, however many
    /// others a merge added. A card with no alias record yet (a store not yet repaired) gets its own
    /// Wallet name as its only alias.
    static func card(from record: NSManagedObject, aliasRecords: [NSManagedObject]) -> CardSnapshot? {
        guard let id = record.uuid("id"), let walletName = record.string("walletName") else { return nil }
        let creatingKey = record.string("normalizedWalletName")
        var aliases = aliasRecords.sorted(by: isOrderedBefore).compactMap(alias(from:))
        if let index = aliases.firstIndex(where: { $0.normalized == creatingKey }) {
            aliases.insert(aliases.remove(at: index), at: 0)
        }
        let first = aliases.first
            ?? CardAlias(walletName: walletName, normalized: creatingKey ?? CardAlias(walletName: walletName).normalized)
        return CardSnapshot(id: id, alias: first, additionalAliases: Array(aliases.dropFirst()),
                            displayName: record.string("displayName"),
                            colorToken: record.string("colorToken") ?? "blue")
    }
    static func alias(from record: NSManagedObject) -> CardAlias? {
        guard let walletName = record.string("walletName"), let normalized = record.string("normalizedWalletName") else { return nil }
        return CardAlias(walletName: walletName, normalized: normalized)
    }
    private static func isOrderedBefore(_ lhs: NSManagedObject, _ rhs: NSManagedObject) -> Bool {
        let (left, right) = (lhs.date("createdAt") ?? .distantPast, rhs.date("createdAt") ?? .distantPast)
        if left != right { return left < right }
        return (lhs.uuid("id")?.uuidString ?? "") < (rhs.uuid("id")?.uuidString ?? "")
    }
    /// Stores a new card together with its aliases, which the caller saves in one transaction.
    static func insert(_ card: CardSnapshot, in context: NSManagedObjectContext, now: Date) {
        _ = StoreFetch.insert(PersistenceModel.Entity.card, in: context, values: [
            "id": card.id, "walletName": card.walletName, "normalizedWalletName": card.normalizedWalletName,
            "displayName": card.displayName, "colorToken": card.colorToken, "createdAt": now, "modifiedAt": now,
        ])
        for alias in card.aliases { insert(alias, for: card.id, in: context, now: now) }
    }
    static func insert(_ alias: CardAlias, for cardID: UUID, in context: NSManagedObjectContext, now: Date) {
        _ = StoreFetch.insert(PersistenceModel.Entity.cardAlias, in: context, values: [
            "id": UUID(), "cardID": cardID, "walletName": alias.walletName,
            "normalizedWalletName": alias.normalized, "createdAt": now,
        ])
    }
}
