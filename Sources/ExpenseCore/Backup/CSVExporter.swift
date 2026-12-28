import Foundation

/// Payments as an RFC 4180 CSV file for spreadsheets (36.13, 36.14): a header, then one row per expense, newest
/// first. Rows end with CRLF. A text cell that starts with "=", "+", "-" or "@" gets a leading apostrophe, so a
/// spreadsheet shows it instead of evaluating it as a formula.
public struct CSVExporter: Sendable {
    public static let header = ["date", "amount", "currency", "merchant", "category", "card", "note", "source", "pending"]

    public init() {}

    /// `categories` and `cards` map identifiers to the names to write; an unknown or missing one writes nothing.
    public func csv(expenses: [ExpenseSnapshot], categories: [UUID: String], cards: [UUID: String],
                    timeZone: TimeZone) -> String {
        // "2027-01-15T10:00:00+02:00": the local time with its UTC offset.
        let dateStyle = Date.ISO8601FormatStyle(timeZone: timeZone).timeZoneSeparator(.colon)
        let ordered = expenses.sorted {
            $0.paymentDate != $1.paymentDate ? $0.paymentDate > $1.paymentDate : $0.id.uuidString > $1.id.uuidString
        }
        let rows = ordered.map { expense -> [String] in
            [
                dateStyle.format(expense.paymentDate),
                expense.money.map { DecimalCodec.encode($0.amount) } ?? "",
                expense.money?.currency.rawValue ?? "",
                Self.text(expense.merchant ?? ""),
                Self.text(expense.categoryID.flatMap { categories[$0] } ?? ""),
                Self.text(expense.cardID.flatMap { cards[$0] } ?? ""),
                Self.text(expense.note ?? ""),
                expense.source.rawValue,
                expense.isPending ? "yes" : "no",
            ]
        }
        return ([Self.header] + rows).map { $0.map(Self.field).joined(separator: ",") + "\r\n" }.joined()
    }

    /// A text cell, made safe for spreadsheets.
    static func text(_ value: String) -> String {
        guard let first = value.first, "=+-@".contains(first) else { return value }
        return "'" + value
    }

    /// A field quoted when it holds a comma, a quote or a line break, with its quotes doubled.
    static func field(_ value: String) -> String {
        // By scalar: "\r\n" is one Character in Swift, which a Character comparison with "\n" would miss.
        guard value.unicodeScalars.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" || $0 == "\r" }) else { return value }
        return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}
