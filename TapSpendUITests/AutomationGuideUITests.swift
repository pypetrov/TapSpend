import XCTest

/// Requirements 5.1, 5.2, 5.4, 5.5 and 5.6 on screen: the guide in onboarding, in Settings and
/// from the Home reminder.
final class AutomationGuideUITests: TapSpendUITestCase {
    private let stepIdentifiers = ["newAutomation", "transaction", "cards", "action", "mapping", "runImmediately"]

    /// The guide's instructions in their on-screen order, as the labels a user reads.
    @MainActor
    private func instructions(in app: XCUIApplication) -> [String] {
        stepIdentifiers.map { name in
            let step = element("automation.step.\(name)", in: app)
            XCTAssertTrue(step.waitForExistence(timeout: 10), "Instruction \(name) is missing")
            return step.label
        }
    }

    /// Requirements 5.1, 5.2, 5.4 and 5.6: the automation step shows the guide with Open Shortcuts.
    @MainActor
    func testAutomationStepShowsTheGuide() {
        let app = launchApp(completedOnboardingSteps: 3)
        XCTAssertTrue(onboardingStep("automationGuide", in: app).waitForExistence(timeout: 10))
        XCTAssertTrue(element("automation.guide", in: app).exists)
        XCTAssertTrue(element("automation.step.mapping", in: app).exists)
        XCTAssertTrue(app.buttons["automation.openShortcuts"].exists)
    }

    /// Requirements 5.4, 5.5 and 5.6: with no capture yet Home shows the reminder, which opens the
    /// guide, and Settings opens the same guide and shows that nothing was captured yet.
    @MainActor
    func testHomeReminderAndSettingsShowTheSameGuide() {
        let app = launchApp(completedOnboardingSteps: 5)
        app.buttons["shell.settings"].tap()
        let lastCapture = element("settings.lastCapture", in: app)
        XCTAssertTrue(lastCapture.waitForExistence(timeout: 10))
        XCTAssertTrue(lastCapture.label.contains("None yet"), "Last capture row: \(lastCapture.label)")
        element("settings.automationGuide", in: app).tap()
        XCTAssertTrue(element("automation.guide", in: app).waitForExistence(timeout: 10))
        XCTAssertTrue(element("automation.step.mapping", in: app).exists)
        app.terminate()
        let home = launchApp(completedOnboardingSteps: 5)
        let reminder = home.buttons["overview.setupReminder"]
        XCTAssertTrue(reminder.waitForExistence(timeout: 10))
        reminder.tap()
        XCTAssertTrue(element("automation.guide", in: home).waitForExistence(timeout: 10))
    }

    /// Requirement 5.6: Settings shows the same six instructions, with the same words and the
    /// same Open Shortcuts button, as the onboarding step.
    @MainActor
    func testSettingsGuideHasTheSameInstructionsAsOnboarding() {
        let onboarding = launchApp(completedOnboardingSteps: 3)
        XCTAssertTrue(onboardingStep("automationGuide", in: onboarding).waitForExistence(timeout: 10))
        let inOnboarding = instructions(in: onboarding)
        onboarding.terminate()

        let settings = launchApp(completedOnboardingSteps: 5)
        openSettingsRow("settings.automationGuide", in: settings)
        XCTAssertTrue(element("automation.guide", in: settings).waitForExistence(timeout: 10))
        let inSettings = instructions(in: settings)
        XCTAssertTrue(settings.buttons["automation.openShortcuts"].exists)

        XCTAssertEqual(inSettings, inOnboarding)
        XCTAssertEqual(Set(inSettings).count, stepIdentifiers.count, "Two instructions read the same")
        XCTAssertFalse(inSettings.contains(""))
    }
}
