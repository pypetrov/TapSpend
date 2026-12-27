import Foundation

extension Decimal {
    /// The value rounded to `fractionDigits` places, exactly, in base 10. `.plain` rounds halves away from zero and
    /// `.down` rounds toward zero. Used only for values that are shown (requirement 32.7).
    public func rounded(toFractionDigits fractionDigits: Int, _ mode: NSDecimalNumber.RoundingMode) -> Decimal {
        var source = self
        var result = Decimal()
        NSDecimalRound(&result, &source, fractionDigits, mode)
        return result
    }
}
