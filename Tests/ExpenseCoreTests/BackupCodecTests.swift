import Foundation
import Testing
@testable import ExpenseCore

/// Requirements 36.3 to 36.6, 36.13 and 36.14: the Backup_File format and the CSV export, by example.
@Suite("Backup codec and CSV export")
struct BackupCodecTests {
    private let codec = BackupCodec()
    private let categoryID = CategoryCatalog.category(forKey: "groceries")!.id

    private func document(expenses: [ExpenseSnapshot] = [], cards: [CardSnapshot] = []) -> BackupDocument {
        BackupDocument(createdAt: Date(timeIntervalSinceReferenceDate: 820_000_000.5), appVersion: "1.0 (7)",
                       categories: CategoryCatalog.builtIn, cards: cards,
                       quickSets: QuickSetState(defaultCategoryIDs: [categoryID]), expenses: expenses)
    }

    @Test func theFileIsSortedJSONWithCanonicalAmountsAndAVersion() throws {
        let expense = ExpenseSnapshot(money: Money(amount: Decimal(string: "12.50")!, currency: .eur), merchant: "Lidl",
                                      paymentDate: Date(timeIntervalSinceReferenceDate: 820_000_000.123456), categoryID: categoryID)
        let text = try #require(String(data: try codec.encode(document(expenses: [expense])), encoding: .utf8))
        #expect(text.contains("\"amount\" : \"12.5\""))
        #expect(text.contains("\"formatVersion\" : 1") && text.contains("\"appVersion\" : \"1.0 (7)\""))
        #expect(text.contains("820000000.123456"))
        // Sorted keys: "amount" comes before "cardID", "appVersion" before "cards".
        #expect(text.range(of: "\"appVersion\"")!.lowerBound < text.range(of: "\"cards\"")!.lowerBound)
    }

    @Test func aNewerOrUnreadableFileIsRefusedBeforeItsRecordsAreRead() {
        #expect(codec.decodeAndValidate(Data("{\"formatVersion\": 2, \"whatever\": true}".utf8)) == .failure(.newerVersion(2)))
        #expect(codec.decodeAndValidate(Data("{\"formatVersion\": 0}".utf8)) == .failure(.unreadable))
        #expect(codec.decodeAndValidate(Data("not json".utf8)) == .failure(.unreadable))
        #expect(codec.decodeAndValidate(Data()) == .failure(.unreadable))
    }

    @Test func amountsMustBeCanonicalPositiveAndPaired() throws {
        let id = UUID()
        let expense = ExpenseSnapshot(id: id, money: Money(amount: 5, currency: .eur), paymentDate: Date(timeIntervalSinceReferenceDate: 0))
        let data = try codec.encode(document(expenses: [expense]))
        for text in ["5.0", "05", "1e1", "-5", " 5"] {
            let edited = try BackupPropertyTests.editAmount(of: id, to: text, in: data)
            #expect(codec.decodeAndValidate(edited) == .failure(.invalidAmount(id)), "\(text)")
        }
        // An amount without a currency, or a currency without an amount.
        var root = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        var expenses = try #require(root["expenses"] as? [[String: Any]])
        expenses[0]["currency"] = nil
        root["expenses"] = expenses
        let unpaired = try JSONSerialization.data(withJSONObject: root)
        #expect(codec.decodeAndValidate(unpaired) == .failure(.invalidAmount(id)))
    }

    @Test func aCardWithoutAWalletNameIsRefused() throws {
        let card = CardSnapshot(walletName: "Revolut Visa")
        let data = try codec.encode(document(cards: [card]))
        var root = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        var cards = try #require(root["cards"] as? [[String: Any]])
        cards[0]["aliases"] = [Any]()
        root["cards"] = cards
        let edited = try JSONSerialization.data(withJSONObject: root)
        #expect(codec.decodeAndValidate(edited) == .failure(.cardWithoutAlias(card.id)))
    }

    @Test func theCSVQuotesEscapesAndGuardsFormulas() {
        let card = CardSnapshot(walletName: "Debit Mastercard", displayName: "UBB, main")
        let newer = ExpenseSnapshot(money: Money(amount: Decimal(string: "12.50")!, currency: .eur), merchant: "=HYPERLINK(\"x\")",
                                    paymentDate: Date(timeIntervalSince1970: 1_800_000_000), source: .automated,
                                    cardID: card.id, categoryID: categoryID, note: "two\nlines")
        let older = ExpenseSnapshot(merchant: "Café", paymentDate: Date(timeIntervalSince1970: 1_799_000_000), source: .automated)
        let csv = CSVExporter().csv(expenses: [older, newer], categories: [categoryID: "Groceries"], cards: [card.id: card.displayName],
                                    timeZone: TimeZone(identifier: "Europe/Sofia")!)
        #expect(csv == "date,amount,currency,merchant,category,card,note,source,pending\r\n"
            + "2027-01-15T10:00:00+02:00,12.5,EUR,\"'=HYPERLINK(\"\"x\"\")\",Groceries,\"UBB, main\",\"two\nlines\",automated,no\r\n"
            + "2027-01-03T20:13:20+02:00,,,Café,,,,automated,yes\r\n")
    }
}
