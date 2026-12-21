import Foundation
import Testing

@testable import ExpenseCore

/// Requirements 5.4 and 5.5: the Home reminder and the latest-capture timestamp.
@Suite("Automation setup state")
struct AutomationSetupStateTests {
    private let moment = Date(timeIntervalSince1970: 1_700_000_000)  // 2023-11-14 22:13:20 UTC
    private let utc = TimeZone(secondsFromGMT: 0)!
    private let english = Locale(identifier: "en_US")

    @Test func withNoCaptureTheReminderShowsAndThereIsNoTimestamp() {
        let state = AutomationSetupState(lastCapture: nil)
        #expect(state.needsSetupReminder)
        #expect(state.lastCaptureText(locale: english, timeZone: utc) == nil)
    }

    @Test func afterACaptureTheReminderIsGoneAndTheTimestampIsShown() throws {
        let state = AutomationSetupState(lastCapture: moment)
        #expect(!state.needsSetupReminder)
        let text = try #require(state.lastCaptureText(locale: english, timeZone: utc))
        #expect(text.contains("Nov 14, 2023"))
        #expect(text.contains("10:13"))
    }

    @Test func theTimestampIsShownInTheGivenTimeZone() throws {
        let state = AutomationSetupState(lastCapture: moment)
        let sofia = try #require(TimeZone(identifier: "Europe/Sofia"))  // UTC+2 in November
        let text = try #require(state.lastCaptureText(locale: english, timeZone: sofia))
        #expect(text.contains("Nov 15, 2023"))
        #expect(text.contains("12:13"))
    }
    @Test func homeShowsAtMostOneBannerAndTheWarningNeedsACapture() {
        #expect(AutomationSetupState(lastCapture: nil).homeBanner == .setupReminder)
        #expect(AutomationSetupState(lastCapture: nil, lastCaptureWasEmpty: true).homeBanner == .setupReminder)
        #expect(AutomationSetupState(lastCapture: moment, lastCaptureWasEmpty: true).homeBanner == .emptyCaptureWarning)
        #expect(AutomationSetupState(lastCapture: moment, lastCaptureWasEmpty: false).homeBanner == nil)
    }
}
