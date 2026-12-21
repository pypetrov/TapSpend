import Foundation
import PropertyBased
import Testing

@testable import ExpenseCore

/// Feature: apple-pay-expense-tracker, Property 19: Empty-capture classification and warning.
/// Validates: Requirements 23.1, 23.3, 23.5, 23.6.
@Suite("Property 19: empty-capture classification and warning")
struct CaptureCompletenessPropertyTests {
    typealias Fields = (amount: String?, merchant: String?, card: String?)
    typealias Capture = (fields: Fields, wallet: String?, time: Date?)

    private static let whitespace: [String] = [" ", "\t", "\u{00A0}", "\u{2003}", "\u{3000}", "\u{2028}", "\n"]
    private static let words: [String] = ["12,50", "Lidl", "Visa •• 4242", "€5", "Кауфланд", "é", "7", "😀"]

    private static func whitespaceRun(_ picks: [Int]) -> String { picks.map { whitespace[$0] }.joined() }

    private static let padding = Gen.int(in: 0...(whitespace.count - 1)).array(of: 0...4)
    /// Raw choices for one field: absence kind, word, leading and trailing whitespace.
    private static let spec = zip(Gen.int(in: 0...2), Gen.int(in: 0...(words.count - 1)), padding, padding)
    private static let walletSpec = zip(Gen.bool, Gen.int(in: 0...(words.count - 1)), padding)
    private static let timeSpec = zip(Gen.bool, Gen.int(in: 0...100_000))

    /// One field: real text padded with whitespace when present, otherwise nil, "" or whitespace only.
    private static func build(_ s: (Int, Int, [Int], [Int]), present: Bool) -> String? {
        if present { return whitespaceRun(s.2) + words[s.1] + whitespaceRun(s.3) }
        switch s.0 {
        case 0: return nil
        case 1: return ""
        default: return whitespaceRun(s.2)
        }
    }

    /// Picks the class first (empty, partial, complete), so each appears in about a third of the cases.
    /// A partial capture has a non-empty, non-full presence mask (1...6).
    private static func makeCapture(
        _ cls: Int, _ mask: Int, _ a: (Int, Int, [Int], [Int]), _ m: (Int, Int, [Int], [Int]), _ c: (Int, Int, [Int], [Int]),
        _ w: (Bool, Int, [Int]), _ t: (Bool, Int)
    ) -> Capture {
        let present: [Bool]
        switch cls {
        case 0: present = [false, false, false]
        case 2: present = [true, true, true]
        default: present = [mask & 1 != 0, mask & 2 != 0, mask & 4 != 0]
        }
        let fields: Fields = (build(a, present: present[0]), build(m, present: present[1]), build(c, present: present[2]))
        let wallet: String? = w.0 ? whitespaceRun(w.2) + words[w.1] : nil
        let time: Date? = t.0 ? Date(timeIntervalSince1970: 1_800_000_000 + TimeInterval(t.1)) : nil
        return (fields, wallet, time)
    }

    private static let capture = zip(Gen.int(in: 0...2), Gen.int(in: 1...6), spec, spec, spec, walletSpec, timeSpec).map {
        makeCapture($0, $1, $2, $3, $4, $5, $6)
    }
    private static let fields = capture.map { $0.fields }

    /// Independent oracle: how many fields contain a non-whitespace character (Unicode White_Space).
    private static func oracle(_ f: Fields) -> CaptureCompleteness {
        let count = [f.amount, f.merchant, f.card].filter { text in
            guard let text else { return false }
            return text.unicodeScalars.contains { !$0.properties.isWhitespace }
        }.count
        return count == 0 ? .empty : (count == 3 ? .complete : .partial)
    }

    @Test func classificationMatchesTheNonWhitespaceFieldCount() async {
        await propertyCheck(count: 200, input: Self.fields) { f in
            let result = CaptureCompleteness.classify(amount: f.amount, merchant: f.merchant, cardName: f.card)
            #expect(result == Self.oracle(f), "fields \(f)")
        }
    }

    @Test func everyClassIsGeneratedOften() async {
        var seen: [CaptureCompleteness: Int] = [:]
        await propertyCheck(count: 200, input: Self.fields) { f in
            seen[Self.oracle(f), default: 0] += 1
        }
        for cls in [CaptureCompleteness.complete, .partial, .empty] { #expect(seen[cls, default: 0] >= 30, "\(cls): \(seen)") }
    }

    @Test func theWalletLabelNeverAffectsTheClassification() async {
        await propertyCheck(count: 200, input: Self.capture) { c in
            // The wallet label is not an input of classify; the oracle must agree whatever it holds.
            let result = CaptureCompleteness.classify(amount: c.fields.amount, merchant: c.fields.merchant, cardName: c.fields.card)
            #expect(result == Self.oracle(c.fields), "wallet \(String(describing: c.wallet))")
        }
    }

    @Test func theWarningShowsExactlyWhenTheLastCaptureWasEmpty() async {
        await propertyCheck(count: 200, input: Self.capture.array(of: 0...8)) { captures in
            var state = AutomationSetupState(lastCapture: nil)
            for c in captures {
                let empty = CaptureCompleteness.classify(amount: c.fields.amount, merchant: c.fields.merchant, cardName: c.fields.card) == .empty
                // A capture always records a moment; when none was supplied it is the receipt time.
                state = AutomationSetupState(lastCapture: c.time ?? Date(timeIntervalSince1970: 1_800_000_000), lastCaptureWasEmpty: empty)
            }
            let expected = captures.last.map { Self.oracle($0.fields) == .empty } ?? false
            #expect(state.showsEmptyCaptureWarning == expected)
        }
    }
}
