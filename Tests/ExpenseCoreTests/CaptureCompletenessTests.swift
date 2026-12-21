import Foundation
import Testing
@testable import ExpenseCore

/// Requirements 23.1 and 23.5: when a capture is an Empty_Capture and how the Home warning follows
/// the latest capture. The generated version of these rules is task 13.4.
@Suite("Capture completeness")
struct CaptureCompletenessTests {
    private let moment = Date(timeIntervalSince1970: 1_700_000_000)

    @Test func missingAndEmptyFieldsAreEmpty() {
        #expect(CaptureCompleteness.classify(amount: nil, merchant: nil, cardName: nil) == .empty)
        #expect(CaptureCompleteness.classify(amount: "", merchant: "", cardName: "") == .empty)
    }

    @Test func whitespaceOnlyFieldsAreEmptyIncludingUnicodeWhitespace() {
        let blank = " \t\n\u{00A0}\u{2003}\u{3000}\u{2028}"
        #expect(CaptureCompleteness.classify(amount: blank, merchant: "  ", cardName: "\u{00A0}") == .empty)
        #expect(CaptureCompleteness.classify(amount: nil, merchant: blank, cardName: "\n") == .empty)
    }

    @Test(arguments: [
        ("12.50", nil, nil), (nil, "Lidl", nil), (nil, nil, "UBB Visa"),
        ("12.50", "Lidl", nil), ("12.50", nil, "UBB Visa"), (nil, "Lidl", "UBB Visa"),
        ("12.50", "\u{00A0}", "  "),
    ] as [(String?, String?, String?)])
    func aCaptureWithSomeButNotAllFieldsIsPartial(amount: String?, merchant: String?, cardName: String?) {
        #expect(CaptureCompleteness.classify(amount: amount, merchant: merchant, cardName: cardName) == .partial)
    }

    @Test func aCaptureWithAllThreeFieldsIsComplete() {
        #expect(CaptureCompleteness.classify(amount: "12.50", merchant: "Lidl", cardName: "UBB Visa") == .complete)
        #expect(CaptureCompleteness.classify(amount: " 1 ", merchant: "\u{00A0}x", cardName: "y\n") == .complete)
    }

    @Test func textInsideAFieldKeepsItPresentWhateverSurroundsIt() {
        #expect(CaptureCompleteness.classify(amount: "\u{00A0} 5 \u{00A0}", merchant: nil, cardName: nil) == .partial)
    }

    @Test func theWarningFollowsTheLatestCaptureOnly() {
        func setup(after captures: [CaptureCompleteness]) -> AutomationSetupState {
            AutomationSetupState(lastCapture: captures.isEmpty ? nil : moment, lastCaptureWasEmpty: captures.last == .empty)
        }
        #expect(!setup(after: []).showsEmptyCaptureWarning)
        #expect(setup(after: [.empty]).showsEmptyCaptureWarning)
        #expect(setup(after: [.complete, .empty]).showsEmptyCaptureWarning)
        #expect(!setup(after: [.empty, .partial]).showsEmptyCaptureWarning)
        #expect(!setup(after: [.empty, .complete]).showsEmptyCaptureWarning)
    }

    @Test func aFlagWithoutACaptureTimeShowsNoWarning() {
        #expect(!AutomationSetupState(lastCapture: nil, lastCaptureWasEmpty: true).showsEmptyCaptureWarning)
        #expect(!AutomationSetupState(lastCapture: moment).showsEmptyCaptureWarning)
    }
}
