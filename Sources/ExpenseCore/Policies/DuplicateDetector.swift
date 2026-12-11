import Foundation

/// Flags a capture that looks like a repeat of one made moments earlier (requirement 6.8).
///
/// The new payment is only *flagged*; it is never deleted automatically.
public struct DuplicateDetector: Sendable {
    /// How long before a capture an identical one still counts as a possible duplicate.
    public static let window: TimeInterval = 60

    public init() {}

    /// True when the candidate has the same card, exact amount and currency, and normalised
    /// merchant as `prior`, and `prior` happened 0 through 60 seconds before it (inclusive).
    /// A missing value only matches another missing value.
    public func isPossibleDuplicate(_ candidate: ExpenseSnapshot, of prior: ExpenseSnapshot) -> Bool {
        let elapsed = candidate.paymentDate.timeIntervalSince(prior.paymentDate)
        guard elapsed >= 0, elapsed <= Self.window else { return false }
        return candidate.cardID == prior.cardID
            && candidate.money == prior.money
            && Self.merchantKey(candidate) == Self.merchantKey(prior)
    }

    public func isPossibleDuplicate(_ candidate: ExpenseSnapshot, among history: [ExpenseSnapshot]) -> Bool {
        history.contains { $0.id != candidate.id && isPossibleDuplicate(candidate, of: $0) }
    }

    private static func merchantKey(_ expense: ExpenseSnapshot) -> String? {
        guard let key = expense.normalizedMerchant, !key.isEmpty else { return nil }
        return key
    }
}
