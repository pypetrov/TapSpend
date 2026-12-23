import XCTest

/// Requirements 27.1 and 27.2: the tab bar shows Home, Activity, Insights and Settings in that order, the app opens
/// on Home and each tab can be selected. The picker over another tab (27.19) is covered by `AppRouterTests`.
final class TabNavigationUITests: TapSpendUITestCase {
    @MainActor
    func testTabsAreInOrderHomeIsSelectedAtLaunchAndEachTabOpens() {
        let app = launchApp(completedOnboardingSteps: 5)
        let tabBar = app.tabBars.firstMatch
        XCTAssertTrue(tabBar.waitForExistence(timeout: 10), "There is no tab bar")
        let titles = tabBar.buttons.allElementsBoundByIndex.map(\.label)
        XCTAssertEqual(titles, ["Home", "Activity", "Insights", "Settings"])
        XCTAssertTrue(tabBar.buttons["Home"].isSelected, "Home is not selected at launch")
        XCTAssertTrue(app.buttons["shell.add"].exists, "Home shows no Add expense button")
        for title in ["Activity", "Insights", "Settings", "Home"] {
            openTab(title, in: app)
            XCTAssertTrue(tabBar.buttons[title].isSelected, "\(title) did not become selected")
        }
    }
}
