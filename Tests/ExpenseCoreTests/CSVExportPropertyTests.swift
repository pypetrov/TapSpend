import Foundation
import PropertyBased
import Testing
@testable import ExpenseCore

/// Feature: apple-pay-expense-tracker, Property 33: CSV export.
/// Validates: Requirements 36.13, 36.14.
@Suite("Property 33: CSV export")
struct CSVExportPropertyTests {
    private static let sofia = TimeZone(identifier: "Europe/Sofia")!

    @Test func aReferenceReaderGetsEveryPaymentBackNewestFirst() async {
        await propertyCheck(count: 300, input: Gen.int(in: 0...Int(Int32.max))) { seed in
            let document = BackupGen.document(seed: seed)
            let categoryNames = Dictionary(uniqueKeysWithValues: document.categories.map { ($0.id, $0.name) })
            let cardNames = Dictionary(uniqueKeysWithValues: document.cards.map { ($0.id, $0.displayName) })
            let csv = CSVExporter().csv(expenses: document.expenses, categories: categoryNames, cards: cardNames,
                                        timeZone: Self.sofia)
            let rows = Self.read(csv)
            #expect(rows.first == CSVExporter.header)
            #expect(rows.count == document.expenses.count + 1)
            let newestFirst = document.expenses.sorted {
                $0.paymentDate != $1.paymentDate ? $0.paymentDate > $1.paymentDate : $0.id.uuidString > $1.id.uuidString
            }
            for (expense, row) in zip(newestFirst, rows.dropFirst()) {
                let expected = [
                    expense.money.map { DecimalCodec.encode($0.amount) } ?? "", expense.money?.currency.rawValue ?? "",
                    Self.safe(expense.merchant ?? ""), Self.safe(expense.categoryID.flatMap { categoryNames[$0] } ?? ""),
                    Self.safe(expense.cardID.flatMap { cardNames[$0] } ?? ""), Self.safe(expense.note ?? ""),
                    expense.source.rawValue, expense.categoryID == nil ? "yes" : "no",
                ]
                #expect(Array(row.dropFirst()) == expected)
                // The local time with its offset, to the second.
                let date = try Date.ISO8601FormatStyle(timeZone: Self.sofia).parse(row[0])
                #expect(abs(date.timeIntervalSince(expense.paymentDate)) < 1)
                #expect(row[0].hasSuffix(":00") && (row[0].contains("+02:00") || row[0].contains("+03:00")))
            }
        }
    }

    /// The formula rule, written independently: a leading "=", "+", "-" or "@" gets an apostrophe.
    static func safe(_ text: String) -> String {
        guard let first = text.unicodeScalars.first, ["=", "+", "-", "@"].contains(first) else { return text }
        return "'" + text
    }

    /// A small RFC 4180 reader: quoted fields may hold commas, doubled quotes and line breaks; rows end with CRLF.
    static func read(_ csv: String) -> [[String]] {
        var rows: [[String]] = []
        var row: [String] = []
        var field = String.UnicodeScalarView()
        var quoted = false
        let scalars = Array(csv.unicodeScalars)
        var index = 0
        while index < scalars.count {
            let scalar = scalars[index]
            if quoted {
                if scalar == "\"" {
                    if index + 1 < scalars.count, scalars[index + 1] == "\"" { field.append("\""); index += 1 } else { quoted = false }
                } else {
                    field.append(scalar)
                }
            } else if scalar == "\"" {
                quoted = true
            } else if scalar == "," {
                row.append(String(field)); field = .init()
            } else if scalar == "\r", index + 1 < scalars.count, scalars[index + 1] == "\n" {
                row.append(String(field)); field = .init()
                rows.append(row); row = []
                index += 1
            } else {
                field.append(scalar)
            }
            index += 1
        }
        return rows
    }
}
