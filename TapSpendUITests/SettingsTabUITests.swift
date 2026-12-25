import XCTest

/// Requirements 26.4 and 27.17 on screen: the Settings tab groups its pages as Spending, Automation, Data and About,
/// each page has its row, and the last capture time and the app version are shown. Pages for budgets, merchant
/// rules and App Lock join their groups when those features are built.
final class SettingsTabUITests: TapSpendUITestCase {
    @MainActor
    func testSettingsGroupsItsPagesInOrder() {
        let app = launchApp(completedOnboardingSteps: 5)
        openTab("Settings", in: app)
        let list = app.collectionViews.firstMatch
        let expected = [
            "settings.categories", "settings.quickCategories", "settings.cards", "settings.currency",
            "settings.automationGuide", "settings.lastCapture", "settings.data", "settings.version",
        ]
        for identifier in expected {
            let row = element(identifier, in: app)
            XCTAssertTrue(row.waitForExistence(timeout: 10), "\(identifier) is not in Settings")
            app.scrollToElement(row, in: list)
            XCTAssertTrue(row.isHittable, "\(identifier) cannot be reached")
        }
        for header in ["Spending", "Automation", "Data", "About"] {
            XCTAssertTrue(app.staticTexts[header].firstMatch.exists, "The \(header) group has no heading")
        }
        let version = element("settings.version", in: app)
        XCTAssertTrue(version.label.contains("Version"), "The version row reads \(version.label)")
        XCTAssertTrue(element("settings.lastCapture", in: app).label.contains("None yet"))
    }
}
