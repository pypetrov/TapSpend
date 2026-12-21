import Foundation

/// How much of a payment the Wallet automation delivered (requirement 23).
public enum CaptureCompleteness: String, Codable, Sendable {
    /// Amount, merchant and card name all arrived.
    case complete
    /// Some but not all of amount, merchant and card name arrived.
    case partial
    /// None of amount, merchant and card name arrived: the automation sends no payment details.
    case empty

    /// A field is present when it is non-nil and not empty after trimming Unicode whitespace.
    /// The wallet label is not an input here: it is a free note, so a capture with only a label is
    /// still `empty` (design: "the wallet label is ignored").
    public static func classify(amount: String?, merchant: String?, cardName: String?) -> CaptureCompleteness {
        let presentCount = [amount, merchant, cardName].filter(isPresent).count
        switch presentCount {
        case 0: return .empty
        case 3: return .complete
        default: return .partial
        }
    }

    private static func isPresent(_ text: String?) -> Bool {
        guard let text else { return false }
        return !TextNormalizer.collapseWhitespace(text).isEmpty
    }
}
