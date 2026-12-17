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

    private func step(_ name: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["onboarding.\(name)"]
    }
}
