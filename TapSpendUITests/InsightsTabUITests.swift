import XCTest

/// Requirements 27.13 to 27.16 and 28.1 on screen. The data is the insights seed: EUR payments at "Insights
/// fixture" (four, 72.50 in all) and "Insights pending" (7.50), 80.00 in total, and nothing in the preceding month.
final class InsightsTabUITests: TapSpendUITestCase {
    /// The tab shows the totals, the average per day, the change from the preceding period and the top
    /// merchants, and no payment list.
    @MainActor
    func testTheTabShowsTotalsAverageChangeAndTopMerchants() {
        let app = launchInsights()
        openTab("Insights", in: app)
        waitForLabel("insights.total.EUR", containing: ["80.00", "5 expenses"], in: app)
        let average = element("insights.average.EUR", in: app)
        XCTAssertTrue(average.waitForExistence(timeout: 10), "The average per day is not shown")
        XCTAssertTrue(average.label.contains("Average per day"), "The average reads \(average.label)")
        waitForLabel("insights.change.EUR", containing: ["€80.00 more than the previous period", "€0.00"], in: app)
        let scroll = app.scrollViews.firstMatch
        let merchant = element("insights.merchant.EUR.insights-fixture", in: app)
        app.scrollToElement(merchant, in: scroll)
        XCTAssertTrue(merchant.label.contains("72.50") && merchant.label.contains("4 expenses"), "The merchant reads \(merchant.label)")
        XCTAssertTrue(element("insights.merchant.EUR.insights-pending", in: app).exists, "The second merchant is missing")
        XCTAssertFalse(
            app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'history.row.'")).firstMatch.exists,
            "The Insights tab lists payments")
    }

    /// Requirement 28.1: the filters are one shared state, so a card chosen on Insights is still chosen on Activity.
    @MainActor
    func testTheFiltersAreSharedWithTheActivityTab() {
        let app = launchInsights()
        openTab("Insights", in: app)
        waitForLabel("insights.total.EUR", containing: ["80.00"], in: app)
        chooseFilterItem("UBB Mastercard", from: overviewFilter("card", in: app), in: app)
        waitForLabel("insights.total.EUR", containing: ["20.00", "1 expense"], in: app)
        openTab("Activity", in: app)
        let card = overviewFilter("card", in: app)
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        XCTAssertEqual(card.value as? String, "UBB Mastercard", "Activity does not show the card chosen on Insights")
    }
}
