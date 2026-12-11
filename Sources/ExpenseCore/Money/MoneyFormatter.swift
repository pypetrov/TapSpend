import Foundation

/// Display formatting only. Stored values are never rounded or altered.
public struct MoneyFormatter: Sendable {
    public var locale: Locale

    public init(locale: Locale = .current) {
        self.locale = locale
    }

    /// Formats in the money's own currency using the locale's conventions (requirement 17.4).
    public func string(for money: Money) -> String {
        money.amount.formatted(.currency(code: money.currency.rawValue).locale(locale))
    }
}
