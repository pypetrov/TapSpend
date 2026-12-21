import XCTest
/// Requirements 23.3 and 23.4 on screen: Home warns that the automation is not sending payment details while
/// the latest automated capture was empty, in place of the setup reminder, and its button opens the guide.
/// The capture is a launch fixture (`-tapspend.uiTest.lastCapture empty`); how captures change the warning
/// is covered by the unit tests, which run the real intent.
final class EmptyCaptureWarningUITests: TapSpendUITestCase {
    @MainActor
    func testTheWarningShowsInPlaceOfTheSetupReminderAndItsButtonOpensTheGuide() {
        let app = launchApp(completedOnboardingSteps: 5, extraArguments: ["-tapspend.uiTest.lastCapture", "empty"])
        let warning = element("overview.emptyCaptureWarning", in: app)
        XCTAssertTrue(warning.waitForExistence(timeout: 10), "Home shows no empty-capture warning")
        XCTAssertTrue(warning.label.contains("isn't sending payment details"), "Warning: \(warning.label)")
        XCTAssertFalse(app.buttons["overview.setupReminder"].exists, "Home shows both banners")
        let fix = app.buttons["overview.emptyCaptureWarning.fix"]
        XCTAssertTrue(fix.exists, "The warning has no Fix setup button")
        fix.tap()
        XCTAssertTrue(element("automation.guide", in: app).waitForExistence(timeout: 10), "The guide did not open")
    }
}
