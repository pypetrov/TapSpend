import Foundation

/// Whether a figure is more, less or the same as the one it is compared with (requirement 37.6).
public enum ChangeDirection: Sendable, Equatable, CaseIterable {
    case more, less, same

    /// From the exact difference, current minus previous.
    public init(difference: Decimal) {
        self = difference > 0 ? .more : difference < 0 ? .less : .same
    }

    /// From the difference as it is shown in `currency`: one that rounds to zero is the same, so the screen never
    /// says "€0.00 more". Rounding is half away from zero, like the shown amounts.
    public init(difference: Decimal, currency: CurrencyCode) {
        self.init(difference: difference.rounded(toFractionDigits: CurrencyMetadata.fractionDigits(for: currency), .plain))
    }
}
