import XCTest

/// Requirements 14.8, 14.10 and 14.12 on screen, over the `insights` seed (see `InsightsFixture`): the chart of each
/// currency on the Insights tab, a tapped payment on the Activity tab opening in the editor with the Insights total
/// following its change, and the empty state with its Add expense action. The day grouping of the list is covered
/// by `ActivityUITests`.
final class InsightsHistoryUITests: TapSpendUITestCase {
    @MainActor
    func testEachCurrencyHasAChart() {
        let app = launchInsightsTab()
        guard waitForPickerElement("insights.section.USD", in: app, "The insights did not appear") else { return }
        waitForLabel("insights.total.EUR", containing: ["80.00", "5 expenses"], in: app)
        XCTAssertTrue(element("insights.chart.EUR", in: app).exists, "There is no EUR chart")
        XCTAssertTrue(element("insights.chart.USD", in: app).exists, "There is no USD chart")
        XCTAssertFalse(element("overview.empty", in: app).exists, "The empty state shows with data")
        attachScreenshot(named: "insights-charts")
        // Requirement 33.12: a tap on the largest sector (Groceries, 53 %, from 12 o'clock past 6 o'clock), near its
        // top where the tab bar never covers it, names it in the centre; a second tap clears it.
        let donut = element("insights.donut.EUR", in: app)
        // The pace section above it puts the donut below the first screen.
        app.scrollToElement(donut, in: app.scrollViews.firstMatch)
        app.revealBelowNavigationBar(donut, in: app.scrollViews.firstMatch)
        let ring = donut.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .withOffset(CGVector(dx: donut.frame.height * 0.14, dy: -donut.frame.height * 0.375))
        ring.tap()
        waitForLabel("insights.donut.EUR.centre", containing: ["Groceries", "€42.50", "53.1%"], in: app)
        attachScreenshot(named: "insights-donut-selected")
        ring.tap()
        let centre = element("insights.donut.EUR.centre", in: app)
        let deadline = Date().addingTimeInterval(10)
        while centre.exists && Date() < deadline { Thread.sleep(forTimeInterval: 0.25) }
        XCTAssertFalse(centre.exists, "A second tap did not clear the sector")
    }

    @MainActor
    func testOpeningAFiledPaymentEditsItAndTheInsightsTotalFollowsTheChange() {
        let app = launchInsights()
        openTab("Activity", in: app)
        let list = element("activity.list", in: app)
        XCTAssertTrue(list.waitForExistence(timeout: 15), "The Activity list did not appear")
        let row = historyRow(containing: "30.00", in: app)
        app.scrollToElement(row, in: list)
        row.tap()
        guard waitForPickerElement("expense.form", in: app, "The edit form did not open") else { return }
        let amount = app.textFields["expense.form.amount"]
        XCTAssertTrue(amount.waitForExistence(timeout: 10))
        let shown = amount.value as? String ?? ""
        XCTAssertTrue(["30.00", "30,00"].contains(shown), "The form shows the amount as \"\(shown)\"")
        enterText("40", replacing: shown, into: amount)
        app.buttons["expense.form.save"].tap()
        waitForFormToClose(in: app)
        openTab("Insights", in: app)
        waitForLabel("insights.total.EUR", containing: ["90.00", "5 expenses"], in: app)
    }

    @MainActor
    func testAFilterWithNoMatchShowsTheEmptyStateWhoseButtonOpensTheForm() {
        let app = launchInsightsTab()
        guard waitForPickerElement("insights.section.EUR", in: app, "The insights did not appear") else { return }
        waitForLabel("insights.total.EUR", containing: ["80.00", "5 expenses"], in: app)
        // The seed stores no Coffee expense, and Coffee is near the top of the menu at any text size.
        chooseFilterItem("Coffee", from: overviewFilter("category", in: app), in: app)
        XCTAssertTrue(element("overview.empty", in: app).waitForExistence(timeout: 10), "The empty state did not show")
        XCTAssertFalse(element("insights.section.EUR", in: app).exists, "The totals show with no match")
        attachScreenshot(named: "insights-empty")
        let add = app.buttons["overview.empty.add"]
        XCTAssertTrue(add.waitForExistence(timeout: 10), "The empty state has no Add expense button")
        add.tap()
        XCTAssertTrue(element("expense.form", in: app).waitForExistence(timeout: 10), "The form did not open")
    }
}
