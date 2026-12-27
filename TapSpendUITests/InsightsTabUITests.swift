import XCTest

/// Requirements 27.13 to 27.16 and 28.1 on screen. The data is the insights seed: EUR payments at "Insights
/// fixture" (four, 72.50 in all) and "Insights pending" (7.50), 80.00 in total, and nothing in the preceding month.
final class InsightsTabUITests: TapSpendUITestCase {
    /// The tab shows the totals, the average per day, the spending pace with its chart and the top merchants,
    /// and no payment list.
    @MainActor
    func testTheTabShowsTotalsAverageChangeAndTopMerchants() {
        let app = launchInsights()
        openTab("Insights", in: app)
        waitForLabel("insights.total.EUR", containing: ["80.00", "5 expenses"], in: app)
        let average = element("insights.average.EUR", in: app)
        XCTAssertTrue(average.waitForExistence(timeout: 10), "The average per day is not shown")
        XCTAssertTrue(average.label.contains("Average per day"), "The average reads \(average.label)")
        // This month is a Current_Period: the pace section compares with the previous period instead of the change
        // line (requirements 27.16, 32.2 to 32.4 and 32.13).
        waitForLabel("insights.pace.EUR", containing: ["Spent so far: €80.00", "Previous period: €0.00",
                                                        "more than at this point of the previous period"], in: app)
        XCTAssertFalse(element("insights.change.EUR", in: app).exists, "The change line shows next to the pace section")
        let scroll = app.scrollViews.firstMatch
        // A tap on today's end of the cumulative chart reads out both running totals (32.11).
        let paceChart = element("insights.pace.EUR.chart", in: app)
        app.scrollToElement(paceChart, in: scroll)
        app.revealBelowNavigationBar(paceChart, in: scroll)
        paceChart.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5)).tap()
        waitForLabel("insights.pace.EUR.readout", containing: ["€80.00 so far", "€0.00 by the same day of the previous period"], in: app)
        attachScreenshot(named: "insights-pace")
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
