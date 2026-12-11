import Foundation

/// A validated ISO 4217 currency code: exactly three uppercase ASCII letters.
public struct CurrencyCode: RawRepresentable, Hashable, Comparable, Sendable, Codable, CustomStringConvertible {
    public let rawValue: String

    /// Returns nil unless `rawValue` is exactly three uppercase ASCII letters.
    public init?(rawValue: String) {
        let bytes = Array(rawValue.utf8)
        guard bytes.count == 3, bytes.allSatisfy({ $0 >= 65 && $0 <= 90 }) else { return nil }
        self.rawValue = rawValue
    }

    /// Accepts any letter case ("eur" becomes "EUR").
    public init?(_ code: String) {
        self.init(rawValue: code.uppercased())
    }

    private init(unchecked code: String) { self.rawValue = code }

    public init(from decoder: any Decoder) throws {
        let text = try decoder.singleValueContainer().decode(String.self)
        guard let code = CurrencyCode(rawValue: text) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath,
                                                    debugDescription: "Invalid currency code '\(text)'"))
        }
        self = code
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }

    public static func < (lhs: CurrencyCode, rhs: CurrencyCode) -> Bool { lhs.rawValue < rhs.rawValue }
    public var description: String { rawValue }

    public static let eur = CurrencyCode(unchecked: "EUR")
    public static let usd = CurrencyCode(unchecked: "USD")
    public static let gbp = CurrencyCode(unchecked: "GBP")
    public static let bgn = CurrencyCode(unchecked: "BGN")
    public static let pln = CurrencyCode(unchecked: "PLN")
    public static let czk = CurrencyCode(unchecked: "CZK")
    public static let huf = CurrencyCode(unchecked: "HUF")
    public static let ron = CurrencyCode(unchecked: "RON")
    public static let tryLira = CurrencyCode(unchecked: "TRY")
    public static let chf = CurrencyCode(unchecked: "CHF")
    public static let jpy = CurrencyCode(unchecked: "JPY")
}
