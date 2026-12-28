import Foundation
import PropertyBased
import Testing
@testable import ExpenseCore

/// Feature: apple-pay-expense-tracker, Property 32: Backup round trip and validation.
/// Validates: Requirements 36.2, 36.3, 36.4, 36.5, 36.6, 36.11, 36.12.
@Suite("Property 32: backup round trip and validation")
struct BackupPropertyTests {
    private let codec = BackupCodec()

    @Test func anEncodedBackupReadsBackAsTheSameRecords() async {
        await propertyCheck(count: 500, input: Gen.int(in: 0...Int(Int32.max))) { seed in
            let document = BackupGen.document(seed: seed)
            let data = try codec.encode(document)
            #expect(codec.decodeAndValidate(data) == .success(document))
            // Writing the same content twice gives the same bytes (sorted keys, sorted card sets).
            #expect(try codec.encode(document) == data)
        }
    }

    /// Each single corruption is rejected with its own issue (36.4 to 36.6).
    @Test func eachSingleCorruptionIsRejectedWithItsIssue() async {
        await propertyCheck(count: 500, input: Gen.int(in: 0...Int(Int32.max)), Gen.int(in: 0...9)) { seed, kind in
            var document = BackupGen.document(seed: seed)
            // Corruptions that need a payment with an amount, or a card, get one first.
            let anyCategory = document.categories[0].id
            if document.expenses.allSatisfy({ $0.money == nil }) {
                document.expenses.append(ExpenseSnapshot(money: Money(amount: 3, currency: .eur), paymentDate: Date(timeIntervalSinceReferenceDate: 0),
                                                         categoryID: anyCategory))
            }
            if document.cards.isEmpty { document.cards.append(CardSnapshot(walletName: "Debit Mastercard")) }
            let paid = document.expenses.firstIndex { $0.money != nil }!
            let stray = UUID()
            var data: Data?
            let expected: BackupIssue
            switch kind {
            case 0:
                document.formatVersion = BackupDocument.currentVersion + 1
                expected = .newerVersion(BackupDocument.currentVersion + 1)
            case 1:
                document.expenses[paid] = document.expenses[paid].withID(anyCategory)
                expected = .duplicateID(anyCategory)
            case 2:
                document.expenses[paid].categoryID = stray
                expected = .missingCategory(stray)
            case 3:
                document.expenses[paid].cardID = stray
                expected = .missingCard(stray)
            case 4:
                document.expenses[paid].money = Money(amount: 0, currency: .eur)
                expected = .invalidAmount(document.expenses[paid].id)
            case 5:
                // A non-canonical amount can only come from an edited file.
                data = try Self.editAmount(of: document.expenses[paid].id, to: "12.50", in: try codec.encode(document))
                expected = .invalidAmount(document.expenses[paid].id)
            case 6:
                let removed = document.categories.remove(at: Int.random(in: 0..<CategoryCatalog.builtIn.count))
                // Payments and quick sets pointing at it would fail later checks; the built-in check comes first.
                expected = .missingBuiltIn(removed.builtInKey!)
            case 7:
                document.cards[0].aliases.append(document.cards[0].aliases[0])
                expected = .duplicateAlias(document.cards[0].aliases[0].normalized)
            case 8:
                document.quickSets.defaultCategoryIDs = []
                expected = .invalidQuickSet
            default:
                data = Data("{\"formatVersion\": 1, \"categories\": [".utf8)
                expected = .unreadable
            }
            let corrupted = try data ?? codec.encode(document)
            #expect(codec.decodeAndValidate(corrupted) == .failure(expected), "corruption \(kind)")
        }
    }

    /// Replaces one expense's amount text in the encoded JSON.
    static func editAmount(of id: UUID, to text: String, in data: Data) throws -> Data {
        var root = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        var expenses = try #require(root["expenses"] as? [[String: Any]])
        let index = try #require(expenses.firstIndex { ($0["id"] as? String) == id.uuidString })
        expenses[index]["amount"] = text
        root["expenses"] = expenses
        return try JSONSerialization.data(withJSONObject: root)
    }
}
