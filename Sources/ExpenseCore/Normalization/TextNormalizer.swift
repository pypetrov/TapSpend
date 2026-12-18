import Foundation

public enum TextNormalizer {
    private static let posix = Locale(identifier: "en_US_POSIX")

    /// Wallet-card and merchant matching key: trimmed, whitespace collapsed to single
    /// spaces, and case- and diacritic-insensitive. Idempotent.
    public static func walletOrMerchant(_ value: String) -> String {
        collapseWhitespace(value).folding(options: [.caseInsensitive, .diacriticInsensitive], locale: posix)
    }

    /// Category-name comparison key: trimmed, whitespace collapsed, case-insensitive only.
    public static func categoryName(_ value: String) -> String {
        collapseWhitespace(value).folding(options: [.caseInsensitive], locale: posix)
    }

    /// Trims and collapses every run of Unicode whitespace to one space.
    public static func collapseWhitespace(_ value: String) -> String {
        value.split(whereSeparator: { $0.isWhitespace || $0.isNewline }).joined(separator: " ")
    }
}
