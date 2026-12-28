import XCTest
/// Requirement 37 at the largest accessibility text size (AX5): the type specimen, Home and Insights keep their order
/// of prominence and read each label with its value. The screenshots are reviewed by eye.
final class TextHierarchyUITests: TapSpendUITestCase {
    @MainActor
    func testTheTextRolesHoldAtTheLargestTextSize() {
        let configuration = ScreenshotConfiguration.lightAccessibilityAX5
        apply(configuration)
        captureTypeSpecimen(in: configuration)
        let app = launchInsightsTab(extraArguments: configuration.launchArguments)
        // A label and its value are one element, label first (37.4).
        waitForLabel("insights.pace.EUR", containing: ["Spent so far, €80.00", "Projected total,"], in: app)
        captureScreen("insights", in: configuration)
        app.swipeUp()
        captureScreen("insights-2", in: configuration)
        openTab("Home", in: app)
        waitForLabel("home.summary.EUR", containing: ["Last month, €0.00", "more than last month"], in: app)
        captureScreen("home", in: configuration)
        app.swipeUp()
        captureScreen("home-2", in: configuration)
    }
}
