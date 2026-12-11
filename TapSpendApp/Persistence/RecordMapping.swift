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
        record.setValue(expense.money.map { String(Double(truncating: $0.amount as NSNumber)) }, forKey: "amountCanonical")
        record.setValue(expense.money?.currency.rawValue, forKey: "currencyCode")
        record.setValue(expense.rawAmountText, forKey: "rawAmountText")
        record.setValue(expense.merchant, forKey: "merchant")
        record.setValue(expense.normalizedMerchant, forKey: "normalizedMerchant")
        record.setValue(nil as String?, forKey: "walletLabel")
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

    static func card(from record: NSManagedObject) -> CardSnapshot? {
        guard let id = record.uuid("id"), let walletName = record.string("walletName") else { return nil }
        var card = CardSnapshot(id: id, walletName: walletName,
                                displayName: record.string("displayName"),
                                colorToken: record.string("colorToken") ?? "blue")
        // The stored key is authoritative; it never changes when the card is renamed.
        if let stored = record.string("normalizedWalletName") { card.normalizedWalletName = stored }
        return card
    }

    static func insert(_ card: CardSnapshot, in context: NSManagedObjectContext, now: Date) {
        _ = StoreFetch.insert(PersistenceModel.Entity.card, in: context, values: [
            "id": card.id, "walletName": card.walletName, "normalizedWalletName": card.normalizedWalletName,
            "displayName": card.displayName, "colorToken": card.colorToken, "createdAt": now, "modifiedAt": now,
        ])
    }
}
