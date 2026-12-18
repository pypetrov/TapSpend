import XCTest

/// What every TapSpend UI test shares: starting the app in a known onboarding state, finding
/// elements by accessibility identifier and typing into fields.
///
/// The simulator keeps the app's store and preferences between tests, so a test owns the state it
/// asserts on: it sets the starting point with launch arguments and uses names that are unique to
/// the run, or restores what it changed.
class TapSpendUITestCase: XCTestCase {
    /// Starts the app with its saved state set through launch arguments, which act as defaults for
    /// this launch only. The onboarding step is the test's starting point, and an empty capture
    /// time is not a date, so the app sees "no automated capture yet".
    @MainActor
    func launchApp(completedOnboardingSteps: Int) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "-tapspend.onboarding.completedStep", String(completedOnboardingSteps),
            "-tapspend.lastAutomatedCapture", "",
        ]
        app.launch()
        return app
    }

    /// The element with this identifier, whatever its type.
    @MainActor
    func element(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)[identifier]
    }

    /// An onboarding step's container, such as `privacy` or `quickCategories`.
    @MainActor
    func onboardingStep(_ name: String, in app: XCUIApplication) -> XCUIElement {
        element("onboarding.\(name)", in: app)
    }

    /// Opens the Settings sheet from Home and then one of its rows, such as `settings.cards`.
    @MainActor
    func openSettingsRow(_ identifier: String, in app: XCUIApplication) {
        app.buttons["shell.settings"].tap()
        let row = element(identifier, in: app)
        XCTAssertTrue(row.waitForExistence(timeout: 10), "\(identifier) is not in Settings")
        row.tap()
    }

    /// Types into a field, after `old` text that is replaced when given.
    @MainActor
    func enterText(_ text: String, replacing old: String = "", into field: XCUIElement) {
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        // Tapping the right edge puts the cursor after the existing text.
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        if !old.isEmpty {
            field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count))
        }
        field.typeText(text)
    }
}
