import XCTest

/// Requirements 1.1, 1.2, 1.7 and 1.8 on screen: where onboarding starts, where it resumes, and
/// that it ends at Home without any account.
final class OnboardingUITests: TapSpendUITestCase {
    /// Requirements 1.1 and 1.8 from a known start: onboarding opens at the privacy summary, and
    /// after the app is closed part-way it resumes at the first step that is not done. The first
    /// launch pins the start to step 0 whatever the simulator stored; the relaunch has no
    /// arguments, so it reads what the first launch saved.
    @MainActor
    func testFirstLaunchShowsOnboardingAndResumesAfterRelaunch() {
        let app = launchApp(completedOnboardingSteps: 0)
        XCTAssertTrue(onboardingStep("privacy", in: app).waitForExistence(timeout: 10))
        app.buttons["onboarding.primary"].tap()
        XCTAssertTrue(onboardingStep("quickCategories", in: app).waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["quickSet.row.groceries"].waitForExistence(timeout: 10))
        app.terminate()
        app.launchArguments = []
        app.launch()
        XCTAssertTrue(onboardingStep("quickCategories", in: app).waitForExistence(timeout: 10))
        XCTAssertFalse(onboardingStep("privacy", in: app).exists)
    }

    /// Requirement 1.8 for the App Lock step: a saved count of 4 resumes at the last step, with
    /// none of the earlier ones shown.
    @MainActor
    func testResumesAtTheLastStepWhenFourAreDone() {
        let app = launchApp(completedOnboardingSteps: 4)
        XCTAssertTrue(onboardingStep("appLock", in: app).waitForExistence(timeout: 10))
        for earlier in ["privacy", "quickCategories", "notifications", "automationGuide"] {
            XCTAssertFalse(onboardingStep(earlier, in: app).exists, "\(earlier) is shown again")
        }
    }

    /// Requirements 1.2 and 1.7: the last steps finish at Home using only their own buttons, no
    /// screen on the way asks for an account, and the next launch opens Home directly.
    @MainActor
    func testFinishingOnboardingNeedsNoAccountAndOpensHomeOnEveryLaterLaunch() {
        let app = launchApp(completedOnboardingSteps: 3)
        for step in ["automationGuide", "appLock"] {
            XCTAssertTrue(onboardingStep(step, in: app).waitForExistence(timeout: 10))
            assertNoSignIn(in: app)
            app.buttons["onboarding.primary"].tap()
        }
        XCTAssertTrue(app.buttons["shell.settings"].waitForExistence(timeout: 10), "Home is not shown")
        XCTAssertFalse(onboardingStep("appLock", in: app).exists)
        assertNoSignIn(in: app)
        app.terminate()
        app.launchArguments = []
        app.launch()
        XCTAssertTrue(app.buttons["shell.settings"].waitForExistence(timeout: 10), "Home is not shown after a relaunch")
    }

    /// Requirements 1.4 and 1.5: the notifications step asks for permission when it appears, and a refusal leaves the
    /// step on screen with Continue enabled. UI tests answer the request themselves (`deniedNotificationPermission`),
    /// so no system alert is left in SpringBoard to cover the next screen or the next launch.
    @MainActor
    func testNotificationStepAcceptsARefusalWithoutTheSystemAlert() {
        let app = launchApp(completedOnboardingSteps: 2)
        XCTAssertTrue(onboardingStep("notifications", in: app).waitForExistence(timeout: 10))
        let primary = app.buttons["onboarding.primary"]
        let enabled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isEnabled == true"), object: primary)
        XCTAssertEqual(XCTWaiter().wait(for: [enabled], timeout: 10), .completed, "Continue is not enabled after the refusal")
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        XCTAssertFalse(springboard.alerts.firstMatch.exists, "The system notification alert is on screen")
    }
    /// No password field and no button that offers to sign in or create an account.
    @MainActor
    private func assertNoSignIn(in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(app.secureTextFields.count, 0, "A password field is shown", file: file, line: line)
        let accountButtons = app.buttons.matching(NSPredicate(
            format: "label CONTAINS[c] 'sign in' OR label CONTAINS[c] 'log in' OR label CONTAINS[c] 'account'"
        ))
        XCTAssertEqual(accountButtons.count, 0, "A sign-in button is shown", file: file, line: line)
    }
}
