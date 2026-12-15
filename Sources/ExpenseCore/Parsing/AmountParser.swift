import Foundation

public enum AmountParseError: Error, Equatable, Sendable, CustomStringConvertible {
    /// The text contains no digit.
    case noDigits
    /// The value is zero or negative, or carries a minus sign or accounting parentheses.
    case notPositive
    /// Two or more different currency indicators appear.
    case conflictingCurrencies([CurrencyCode])
    /// Letters or characters that are neither a currency indicator nor part of a number.
    case invalidCharacters(String)
    /// The digits and separators do not form a recognisable number.
    case malformedNumber
    /// More significant digits than an exact decimal can hold.
    case tooLarge

    public var description: String {
        switch self {
        case .noDigits: return "no digits"
        case .notPositive: return "amount is not positive"
        case .conflictingCurrencies(let codes): return "conflicting currencies: \(codes.map(\.rawValue).joined(separator: ", "))"
        case .invalidCharacters(let text): return "unrecognised text '\(text)'"
        case .malformedNumber: return "malformed number"
        case .tooLarge: return "amount is too large"
        }
    }
}

/// Converts the Amount text Wallet passes to the app into exact money (requirement 7).
///
/// Rules, in order:
/// 1. Currency symbols (€ £ $ лв лв. zł Kč Ft lei ₺) and ISO 4217 codes may appear before or
///    after the number. Different currencies in one text are a failure. With no indicator
///    the default currency is used.
/// 2. The last "." or "," is the decimal separator only when 1 to F digits follow it,
///    where F is the currency's number of fraction digits. Every other "." "," space
///    and apostrophe is a grouping separator.
/// 3. Grouping must be consistent: one separator character, groups of exactly three
///    digits after the first, and different from the decimal separator.
/// 4. Zero, negative and non-numeric text are failures.
public struct AmountParser: Sendable {
    public init() {}

    public func parse(_ text: String, defaultCurrency: CurrencyCode) -> Result<Money, AmountParseError> {
        let scalars = Array(Self.normalize(text).unicodeScalars)

        // 1. Pull out currency indicators, keeping everything else as the numeric part.
        var currencies: [CurrencyCode] = []
        var numeric = ""
        var index = 0
        while index < scalars.count {
            let scalar = scalars[index]
            if scalar.properties.isAlphabetic {
                var end = index
                while end < scalars.count, scalars[end].properties.isAlphabetic { end += 1 }
                let word = String(String.UnicodeScalarView(scalars[index..<end]))
                guard let code = Self.currency(forWord: word) else {
                    return .failure(.invalidCharacters(word))
                }
                currencies.append(code)
                index = end
                // "лв." is a symbol with its dot.
                if word.lowercased() == "лв", index < scalars.count, scalars[index] == "." { index += 1 }
                continue
            }
            if let code = Self.currency(forSymbol: scalar) {
                currencies.append(code)
            } else {
                numeric.unicodeScalars.append(scalar)
            }
            index += 1
        }

        let distinct = Array(Set(currencies)).sorted()
        if distinct.count > 1 { return .failure(.conflictingCurrencies(distinct)) }
        let currency = distinct.first ?? defaultCurrency

        // 2. Sanity checks on what is left.
        if numeric.contains(where: { "-−()".contains($0) }) { return .failure(.notPositive) }
        guard numeric.unicodeScalars.contains(where: { $0.value >= 48 && $0.value <= 57 }) else {
            return .failure(.noDigits)
        }
        let body = numeric.trimmingCharacters(in: .whitespaces)
        for character in body where !Self.isNumberCharacter(character) {
            return .failure(.invalidCharacters(String(character)))
        }

        // 3. Read the number.
        guard let digits = Self.plainDigits(from: Array(body),
                                           fractionDigits: CurrencyMetadata.fractionDigits(for: currency)) else {
            return .failure(.malformedNumber)
        }
        guard let value = DecimalCodec.decode(digits) else { return .failure(.tooLarge) }
        guard value > 0 else { return .failure(.notPositive) }
        return .success(Money(amount: value, currency: currency))
    }

    // MARK: - Indicators

    private static func currency(forWord word: String) -> CurrencyCode? {
        let lowered = word.lowercased()
        for entry in CurrencyMetadata.symbols where entry.symbol.unicodeScalars.first?.properties.isAlphabetic == true {
            let symbol = entry.symbol.hasSuffix(".") ? String(entry.symbol.dropLast()) : entry.symbol
            if symbol.lowercased() == lowered { return entry.code }
        }
        if word.count == 3, let code = CurrencyCode(word), CurrencyMetadata.isKnown(code) { return code }
        return nil
    }

    private static func currency(forSymbol scalar: Unicode.Scalar) -> CurrencyCode? {
        let text = String(scalar)
        return CurrencyMetadata.symbols.first { $0.symbol == text }?.code
    }

    // MARK: - Number

    private static func isNumberCharacter(_ character: Character) -> Bool {
        if character.isASCII, character.isNumber { return true }
        return ".,' ".contains(character)
    }

    private static func isDigit(_ character: Character) -> Bool { character.isASCII && character.isNumber }

    /// Returns "integer[.fraction]" using only ASCII digits, or nil if malformed.
    private static func plainDigits(from chars: [Character], fractionDigits: Int) -> String? {
        var integerChars = chars
        var fraction: [Character] = []
        var decimalSeparator: Character?

        if let last = chars.lastIndex(where: { $0 == "." || $0 == "," }) {
            let tail = Array(chars[(last + 1)...])
            if (1...max(fractionDigits, 1)).contains(tail.count), fractionDigits >= 1, tail.allSatisfy(isDigit) {
                decimalSeparator = chars[last]
                integerChars = Array(chars[..<last])
                fraction = tail
            }
        }

        guard let integer = groupedIntegerDigits(integerChars, decimalSeparator: decimalSeparator) else { return nil }
        return fraction.isEmpty ? integer : integer + "." + String(fraction)
    }

    /// Validates grouping and returns the integer digits with separators removed.
    private static func groupedIntegerDigits(_ chars: [Character], decimalSeparator: Character?) -> String? {
        guard !chars.isEmpty else { return nil }
        var groups: [[Character]] = [[]]
        var separator: Character?
        for character in chars {
            if isDigit(character) {
                groups[groups.count - 1].append(character)
            } else {
                if let existing = separator, existing != character { return nil }   // mixed grouping
                if character == decimalSeparator { return nil }                       // clashes with decimal
                separator = character
                groups.append([])
            }
        }
        if groups.count == 1 { return String(groups[0]) }
        guard (1...3).contains(groups[0].count) else { return nil }
        for group in groups.dropFirst() where group.count != 3 { return nil }
        return groups.map { String($0) }.joined()
    }

    // MARK: - Text normalisation

    /// NFC, invisible formatting characters removed, and every Unicode space or apostrophe variant
    /// mapped to its plain form. Wallet may wrap amounts in direction marks or isolates (for
    /// example U+200E or U+2066...U+2069); they carry no meaning for the value.
    private static func normalize(_ text: String) -> String {
        var result = ""
        for scalar in text.precomposedStringWithCanonicalMapping.unicodeScalars {
            if scalar.properties.generalCategory == .format { continue }
            switch scalar.value {
            case 0x00A0, 0x2000...0x200A, 0x202F, 0x205F, 0x3000, 0x0009: result += " "
            case 0x2019, 0x02BC, 0x2018: result += "'"
            default: result.unicodeScalars.append(scalar)
            }
        }
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
