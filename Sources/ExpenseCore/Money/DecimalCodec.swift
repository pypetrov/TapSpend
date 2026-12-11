import Foundation

/// Canonical text form for exact decimals: plain base-10 digits, "." as the separator,
/// no grouping, no exponent, no trailing fraction zeros (for example "1234.5").
/// Storing this string means persistence never goes through binary floating point.
public enum DecimalCodec {
    /// The most significant digits `Decimal` can hold exactly.
    public static let maximumSignificantDigits = 38

    private static let posix = Locale(identifier: "en_US_POSIX")

    public static func encode(_ value: Decimal) -> String {
        var text = "\(value)"
        if text.contains("e") || text.contains("E") {
            // Defensive: expand an exponent form into plain digits.
            text = expand(value)
        }
        if text.contains(".") {
            while text.hasSuffix("0") { text.removeLast() }
            if text.hasSuffix(".") { text.removeLast() }
        }
        if text == "-0" || text.isEmpty { return "0" }
        return text
    }

    /// Requires the whole string to be a plain decimal; returns nil otherwise.
    public static func decode(_ text: String) -> Decimal? {
        let scalars = Array(text.unicodeScalars)
        var index = 0
        if index < scalars.count, scalars[index] == "-" { index += 1 }
        let integerStart = index
        while index < scalars.count, isDigit(scalars[index]) { index += 1 }
        let integerDigits = index - integerStart
        guard integerDigits > 0 else { return nil }
        var fractionDigits = 0
        if index < scalars.count, scalars[index] == "." {
            index += 1
            let fractionStart = index
            while index < scalars.count, isDigit(scalars[index]) { index += 1 }
            fractionDigits = index - fractionStart
            guard fractionDigits > 0 else { return nil }
        }
        guard index == scalars.count else { return nil }
        guard integerDigits + fractionDigits <= maximumSignificantDigits + 4 else { return nil }
        guard let value = Decimal(string: text, locale: posix) else { return nil }
        // Reject anything that was silently rounded or truncated.
        return encode(value) == normalizedInput(text) ? value : nil
    }

    private static func isDigit(_ scalar: Unicode.Scalar) -> Bool { scalar.value >= 48 && scalar.value <= 57 }

    /// Input text with insignificant zeros removed, for comparison with `encode`.
    private static func normalizedInput(_ text: String) -> String {
        var negative = false
        var body = Substring(text)
        if body.hasPrefix("-") { negative = true; body = body.dropFirst() }
        var parts = body.split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
        while parts[0].count > 1, parts[0].hasPrefix("0") { parts[0].removeFirst() }
        var result = parts[0]
        if parts.count == 2 {
            var fraction = parts[1]
            while fraction.hasSuffix("0") { fraction.removeLast() }
            if !fraction.isEmpty { result += "." + fraction }
        }
        if result == "0" { return "0" }
        return (negative ? "-" : "") + result
    }

    private static func expand(_ value: Decimal) -> String {
        // Fallback using string formatting; only reached for unusual descriptions.
        value.formatted(.number.grouping(.never).precision(.fractionLength(0...38)).locale(posix))
    }
}
