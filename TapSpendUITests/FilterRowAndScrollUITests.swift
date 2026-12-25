import XCTest

/// Requirements 28.3 to 28.6, 29.5, 29.6 and 27.8 on screen: the Filter Row at large text, the Activity list keeping
/// its place when the editor closes, and a payment added from Activity showing at once. The data is the insights seed.
final class FilterRowAndScrollUITests: TapSpendUITestCase {
    private static let largeText = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"]

    /// At an accessibility text size the row scrolls sideways, every capsule is at least 44 points tall and
    /// each menu can be reached and used.
    @MainActor
    func testTheMenusStayReachableAndAtLeast44PointsTallAtLargeText() {
        let app = launchInsights(extraArguments: Self.largeText)
        openTab("Insights", in: app)
        waitForLabel("insights.total.EUR", containing: ["80.00"], in: app)
        for name in ["period", "card", "category"] {
            let menu = overviewFilter(name, in: app)
            XCTAssertTrue(menu.waitForExistence(timeout: 10), "The \(name) menu is not shown")
            revealFilterMenu(menu, in: app)
            XCTAssertTrue(menu.isHittable, "The \(name) menu cannot be reached")
            XCTAssertGreaterThanOrEqual(menu.frame.height, 44, "The \(name) menu is \(menu.frame.height) points tall")
        }
        let period = overviewFilter("period", in: app)
        chooseFilterItem("Last month", from: period, in: app)
        XCTAssertEqual(period.value as? String, "Last month")
        chooseFilterItem("Coffee", from: overviewFilter("category", in: app), in: app)
        XCTAssertEqual(overviewFilter("category", in: app).value as? String, "Coffee")
    }

    /// Opening a payment's editor and closing it leaves the list where it was (requirement 29.6).
    @MainActor
    func testActivityKeepsItsPlaceWhenTheEditorCloses() {
        let app = launchInsights()
        openTab("Activity", in: app)
        let list = element("activity.list", in: app)
        XCTAssertTrue(list.waitForExistence(timeout: 15))
        let transport = historyRow(containing: "Transport", in: app)
        app.scrollToElement(transport, in: list)
        let before = transport.frame.minY
        transport.tap()
        XCTAssertTrue(element("expense.form", in: app).waitForExistence(timeout: 10), "The editor did not open")
        app.buttons["expense.form.cancel"].tap()
        waitForFormToClose(in: app)
        XCTAssertTrue(transport.waitForExistence(timeout: 10), "The row is gone after the editor closed")
        XCTAssertEqual(transport.frame.minY, before, accuracy: 2, "The list moved while the editor was open")
    }

    /// A payment saved from the Activity tab's plus button appears in the list without a reload.
    @MainActor
    func testAPaymentAddedFromActivityAppearsAtOnce() {
        let app = launchInsights()
        openTab("Activity", in: app)
        XCTAssertTrue(element("activity.list", in: app).waitForExistence(timeout: 15))
        app.buttons["activity.add"].tap()
        XCTAssertTrue(element("expense.form", in: app).waitForExistence(timeout: 10), "The form did not open")
        enterText("12.34", into: app.textFields["expense.form.amount"])
        chooseExpenseCategory("food", in: app)
        app.buttons["expense.form.save"].tap()
        waitForFormToClose(in: app)
        let added = historyRow(containing: "12.34", in: app)
        XCTAssertTrue(added.waitForExistence(timeout: 10), "The new payment is not listed")
    }
}
