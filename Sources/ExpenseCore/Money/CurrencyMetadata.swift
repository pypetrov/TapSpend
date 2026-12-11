import Foundation

/// Static facts about currencies, checked in so Linux and Apple platforms agree.
public enum CurrencyMetadata {
    /// ISO 4217 code and number of minor-unit digits.
    private static let digitsByCode: [String: Int] = [
        "AED": 2, "ARS": 2, "AUD": 2, "BGN": 2, "BHD": 3, "BRL": 2, "CAD": 2, "CHF": 2,
        "CLP": 0, "CNY": 2, "COP": 2, "CZK": 2, "DKK": 2, "EGP": 2, "EUR": 2, "GBP": 2,
        "HKD": 2, "HRK": 2, "HUF": 2, "IDR": 2, "ILS": 2, "INR": 2, "ISK": 0, "JOD": 3,
        "JPY": 0, "KRW": 0, "KWD": 3, "MAD": 2, "MKD": 2, "MXN": 2, "MYR": 2, "NOK": 2,
        "NZD": 2, "OMR": 3, "PHP": 2, "PLN": 2, "QAR": 2, "RON": 2, "RSD": 2, "RUB": 2,
        "SAR": 2, "SEK": 2, "SGD": 2, "THB": 2, "TND": 3, "TRY": 2, "TWD": 2, "UAH": 2,
        "UGX": 0, "USD": 2, "VND": 0, "ZAR": 2,
    ]

    /// Written symbols the amount parser recognises (requirement 7.3). Compared
    /// case-insensitively; longer symbols are matched first.
    public static let symbols: [(symbol: String, code: CurrencyCode)] = [
        ("€", .eur), ("£", .gbp), ("$", .usd), ("лв.", .bgn), ("лв", .bgn),
        ("zł", .pln), ("Kč", .czk), ("Ft", .huf), ("lei", .ron), ("₺", .tryLira),
    ].sorted { $0.0.count > $1.0.count }

    /// Currencies offered in Settings (requirement 17.1 default is EUR).
    public static let selectableInSettings: [CurrencyCode] =
        [.eur, .usd, .gbp, .bgn, .pln, .czk, .huf, .ron, .tryLira, .chf, .jpy]

    /// Every code the parser accepts.
    public static var allCodes: [CurrencyCode] {
        digitsByCode.keys.compactMap { CurrencyCode(rawValue: $0) }.sorted()
    }

    public static func isKnown(_ code: CurrencyCode) -> Bool { digitsByCode[code.rawValue] != nil }

    /// Minor-unit digits; 2 for codes missing from the table.
    public static func fractionDigits(for code: CurrencyCode) -> Int { digitsByCode[code.rawValue] ?? 2 }
}
