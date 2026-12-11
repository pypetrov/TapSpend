import Foundation
import PropertyBased
@testable import ExpenseCore

/// A generated "Supported_Amount_Style" amount: a positive value written with exactly the
/// currency's number of fraction digits, an optional indicator before or after, and
/// optional grouping in threes. Shared by the amount-parser property tests.
struct AmountSpec: Sendable {
    static let currencies: [CurrencyCode] = [
        .eur, .usd, .gbp, .bgn, .pln, .czk, .huf, .ron, .tryLira, .chf, .jpy,
        CurrencyCode("KWD")!, CurrencyCode("BHD")!, CurrencyCode("ISK")!,
    ]
    static let groupingSeparators: [String?] = [nil, ",", ".", " ", "\u{00A0}", "'"]
    static let spacings: [String] = ["", " ", "\u{00A0}"]

    var currencyIndex: Int
    var integerChunks: [Int]
    var fractionSeed: Int
    var indicatorKind: Int      // 0 none, 1 symbol (code if the currency has none), 2 ISO code
    var atEnd: Bool
    var spacing: Int
    var commaDecimal: Bool
    var groupingIndex: Int
    var symbolChoice: Int

    var currency: CurrencyCode { Self.currencies[currencyIndex] }
    var fractionDigits: Int { CurrencyMetadata.fractionDigits(for: currency) }

    /// Integer digits without grouping, no leading zeros (except a lone "0").
    var integerDigits: String {
        var text = ""
        for (index, chunk) in integerChunks.enumerated() {
            text += index == 0 ? String(chunk) : String(format: "%06d", chunk)
        }
        let stripped = String(text.drop(while: { $0 == "0" }))
        return stripped.isEmpty ? "0" : stripped
    }

    var fractionText: String {
        guard fractionDigits > 0 else { return "" }
        var modulus = 1
        for _ in 0..<fractionDigits { modulus *= 10 }
        let value = fractionSeed % modulus
        return String(format: "%0\(fractionDigits)d", value)
    }

    /// The exact positive value that the text represents.
    var amount: Decimal {
        var integer = integerDigits
        var fraction = fractionText
        if integer == "0", fraction.allSatisfy({ $0 == "0" }) {
            if fractionDigits == 0 { integer = "1" } else { fraction = String(repeating: "0", count: fractionDigits - 1) + "1" }
        }
        let canonical = fractionDigits > 0 ? "\(integer).\(fraction)" : integer
        return DecimalCodec.decode(canonical)!
    }

    var decimalSeparator: String { commaDecimal ? "," : "." }

    /// Grouping separator, or nil. Never equal to the decimal separator when one is written.
    var grouping: String? {
        guard let separator = Self.groupingSeparators[groupingIndex] else { return nil }
        if fractionDigits > 0, separator == decimalSeparator { return nil }
        return separator
    }

    func numberText(negativeSign: String = "") -> String {
        var integer = integerDigits
        var fraction = fractionText
        if integer == "0", fraction.allSatisfy({ $0 == "0" }) {
            if fractionDigits == 0 { integer = "1" } else { fraction = String(repeating: "0", count: fractionDigits - 1) + "1" }
        }
        var grouped = integer
        if let separator = grouping {
            var parts: [String] = []
            var rest = Substring(integer)
            while rest.count > 3 { parts.insert(String(rest.suffix(3)), at: 0); rest = rest.dropLast(3) }
            parts.insert(String(rest), at: 0)
            grouped = parts.joined(separator: separator)
        }
        return negativeSign + grouped + (fractionDigits > 0 ? decimalSeparator + fraction : "")
    }

    var indicator: String? {
        switch indicatorKind {
        case 0: return nil
        case 2: return currency.rawValue
        default:
            let options = CurrencyMetadata.symbols.filter { $0.code == currency }.map(\.symbol)
            return options.isEmpty ? currency.rawValue : options[symbolChoice % options.count]
        }
    }

    func text(wrapping number: String? = nil) -> String {
        let number = number ?? numberText()
        guard let indicator else { return number }
        let space = Self.spacings[spacing]
        return atEnd ? number + space + indicator : indicator + space + number
    }

    /// The default currency to pass to the parser: with an indicator, deliberately a different
    /// currency (so the indicator must win); without one, the intended currency.
    var defaultCurrency: CurrencyCode {
        if indicatorKind == 0 { return currency }
        return Self.currencies[(currencyIndex + 1) % Self.currencies.count]
    }

    static let generator = zip(
        zip(Gen.int(in: 0...(currencies.count - 1)),
            Gen.int(in: 0...999_999).array(of: 1...4),
            Gen.int(in: 0...999_999_999),
            Gen.int(in: 0...2)),
        zip(Gen.bool,
            Gen.int(in: 0...2),
            Gen.bool,
            Gen.int(in: 0...(groupingSeparators.count - 1)),
            Gen.int(in: 0...3))
    ).map { (first: (Int, [Int], Int, Int), second: (Bool, Int, Bool, Int, Int)) -> AmountSpec in
        AmountSpec(currencyIndex: first.0, integerChunks: first.1, fractionSeed: first.2,
                   indicatorKind: first.3, atEnd: second.0, spacing: second.1,
                   commaDecimal: second.2, groupingIndex: second.3, symbolChoice: second.4)
    }
}
