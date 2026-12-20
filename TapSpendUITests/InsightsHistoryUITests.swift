import XCTest
/// Requirements 14.8 to 14.10 and 14.12 on screen, over the `insights` seed (see `InsightsFixture`): the chart
/// of each currency, the expenses grouped by day newest first, a tapped expense opening in the editor with
/// the total following its change, and the empty state with its Add expense action.
final class InsightsHistoryUITests: TapSpendUITestCase {
    @MainActor
    func testEachCurrencyHasAChartAndTheHistoryIsGroupedNewestDayFirst() {
        let app = launchInsights()
        guard waitForPickerElement("insights.section.USD", in: app, "The insights did not appear") else { return }
        waitForLabel("insights.total.EUR", containing: ["80.00", "5 expenses"], in: app)
        XCTAssertTrue(element("insights.chart.EUR", in: app).exists, "There is no EUR chart")
        XCTAssertTrue(element("insights.chart.USD", in: app).exists, "There is no USD chart")
        XCTAssertFalse(element("overview.empty", in: app).exists, "The empty state shows with data")
        // The seed dates one expense on another day of the month, so there are two day groups.
        app.scrollToElement(historyRow(containing: "10.00", in: app), in: app.scrollViews.firstMatch)
        let days = historyDayIdentifiers(in: app)
        XCTAssertEqual(days.count, 2, "The history has the day groups \(days)")
        XCTAssertEqual(days, days.sorted(by: >), "The days are not newest first: \(days)")
        attachScreenshot(named: "insights-history")
    }
    @MainActor
    func testOpeningAFiledExpenseEditsItAndTheTotalFollowsTheChange() {
        let app = launchInsights()
        guard waitForPickerElement("insights.section.EUR", in: app, "The insights did not appear") else { return }
        waitForLabel("insights.total.EUR", containing: ["80.00", "5 expenses"], in: app)
        let row = historyRow(containing: "30.00", in: app)
        app.scrollToElement(row, in: app.scrollViews.firstMatch)
        row.tap()
        guard waitForPickerElement("expense.form", in: app, "The edit form did not open") else { return }
        let amount = app.textFields["expense.form.amount"]
        XCTAssertTrue(amount.waitForExistence(timeout: 10))
        let shown = amount.value as? String ?? ""
        XCTAssertTrue(["30.00", "30,00"].contains(shown), "The form shows the amount as \"\(shown)\"")
        enterText("40", replacing: shown, into: amount)
        app.buttons["expense.form.save"].tap()
        waitForFormToClose(in: app)
        waitForLabel("insights.total.EUR", containing: ["90.00", "5 expenses"], in: app)
    }
    @MainActor
    func testAFilterWithNoMatchShowsTheEmptyStateWhoseButtonOpensTheForm() {
        let app = launchInsights()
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
