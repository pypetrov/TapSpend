import XCTest

final class LaunchTests: XCTestCase {
    /// Requirements 1.1 and 1.8 on a clean install: onboarding opens at the privacy summary, and
    /// after the app is closed part-way it resumes at the first step that is not done.
    @MainActor
    func testFirstLaunchShowsOnboardingAndResumesAfterRelaunch() {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(step("privacy", in: app).waitForExistence(timeout: 10))

        app.buttons["onboarding.primary"].tap()
        XCTAssertTrue(step("quickCategories", in: app).waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["onboarding.category.groceries"].waitForExistence(timeout: 10))

        app.terminate()
        app.launch()
        XCTAssertTrue(step("quickCategories", in: app).waitForExistence(timeout: 10))
        XCTAssertFalse(step("privacy", in: app).exists)
    }

    /// Requirements 5.1, 5.2, 5.4 and 5.6: the automation step shows the guide with Open Shortcuts.
    @MainActor
    func testAutomationStepShowsTheGuide() {
        let app = launchApp(completedOnboardingSteps: 3)
        XCTAssertTrue(step("automationGuide", in: app).waitForExistence(timeout: 10))
        XCTAssertTrue(app.descendants(matching: .any)["automation.guide"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["automation.step.mapping"].exists)
        XCTAssertTrue(app.buttons["automation.openShortcuts"].exists)
    }

    /// Requirements 5.4, 5.5 and 5.6: with no capture yet Home shows the reminder, which opens the
    /// guide, and Settings opens the same guide and shows that nothing was captured yet.
    @MainActor
    func testHomeReminderAndSettingsShowTheSameGuide() {
        let app = launchApp(completedOnboardingSteps: 5)

        app.buttons["shell.settings"].tap()
        let lastCapture = app.descendants(matching: .any)["settings.lastCapture"]
        XCTAssertTrue(lastCapture.waitForExistence(timeout: 10))
        XCTAssertTrue(lastCapture.label.contains("None yet"), "Last capture row: \(lastCapture.label)")
        app.descendants(matching: .any)["settings.automationGuide"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["automation.guide"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.descendants(matching: .any)["automation.step.mapping"].exists)
        app.terminate()

        let home = launchApp(completedOnboardingSteps: 5)
        let reminder = home.buttons["overview.setupReminder"]
        XCTAssertTrue(reminder.waitForExistence(timeout: 10))
        reminder.tap()
        XCTAssertTrue(home.descendants(matching: .any)["automation.guide"].waitForExistence(timeout: 10))
    }

    /// Starts the app with its saved state set through launch arguments, which act as defaults for
    /// this launch only. A UI test owns the state it asserts on, whatever the simulator's app
    /// already stored: the onboarding step is the test's starting point, and an empty capture time
    /// is not a date, so the app sees "no automated capture yet".
    @MainActor
    private func launchApp(completedOnboardingSteps: Int) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "-tapspend.onboarding.completedStep", String(completedOnboardingSteps),
            "-tapspend.lastAutomatedCapture", "",
        ]
        app.launch()
        return app
    }

    private func step(_ name: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["onboarding.\(name)"]
    }
}
