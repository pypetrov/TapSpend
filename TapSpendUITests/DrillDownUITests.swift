import XCTest

/// Requirements 33.10 and 34 on screen, over the insights seed (EUR: Groceries 30.00 and 12.50 on "Revolut Visa",
/// Food 20.00 on "UBB Mastercard", Transport 10.00 with no card, a pending 7.50; USD: Entertainment 25.00; merchant
/// "Insights fixture"). Every figure opens the Activity tab with its filters in the Filter Row, its search or its
/// selected bar, or the Pending Inbox. One launch, in an order where each step's filters do not hide the next figure.
final class DrillDownUITests: TapSpendUITestCase {
    @MainActor
    func testEveryFigureOnInsightsAndHomeOpensItsPayments() {
        let app = launchInsightsTab()
        guard waitForPickerElement("insights.section.EUR", in: app, "The insights did not appear") else { return }
        waitForLabel("insights.total.EUR", containing: ["80.00"], in: app)
        let search = app.searchFields.firstMatch

        // A merchant row sets the search and keeps the filters (34.5).
        tapInsights(element("insights.merchant.EUR.insights-fixture", in: app), in: app)
        XCTAssertTrue(search.waitForExistence(timeout: 10))
        waitForValue(of: search, "Insights fixture")
        XCTAssertEqual(filterValue("category", in: app), "All categories")
        attachScreenshot(named: "drilldown-merchant")

        // A bar opens Activity with that bar selected, and the drill-down clears the search (33.10, 34.8).
        openTab("Insights", in: app)
        let plot = element("insights.chart.EUR.plot", in: app)
        app.revealBelowNavigationBar(plot, in: app.scrollViews.firstMatch)
        plot.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.4)).tap()
        XCTAssertTrue(element("activity.chart.chip", in: app).waitForExistence(timeout: 15), "The bar did not open a selection")
        waitForValue(of: search, "")
        attachScreenshot(named: "drilldown-bar")

        // Uncategorized opens the Pending Inbox (34.2).
        openTab("Insights", in: app)
        tapInsights(element("insights.category.uncategorized", in: app), in: app)
        XCTAssertTrue(element("pending.list", in: app).waitForExistence(timeout: 15), "Uncategorized did not open the Pending Inbox")

        // A card row sets the card and keeps the category (34.3); the Unknown card is not a button (34.4).
        openTab("Insights", in: app)
        let unknown = app.buttons["insights.card.unknown"]
        XCTAssertFalse(unknown.exists, "The Unknown card offers its payments")
        tapInsights(insightsCard("Revolut Visa", in: app), in: app)
        waitForFilter("card", "Revolut Visa", in: app)
        XCTAssertEqual(filterValue("category", in: app), "All categories")
        XCTAssertFalse(element("pending.list", in: app).exists, "The Pending Inbox is still shown")

        // A category row sets the category and keeps the card (34.1).
        openTab("Insights", in: app)
        tapInsights(element("insights.category.groceries", in: app), in: app)
        waitForFilter("category", "Groceries", in: app)
        XCTAssertEqual(filterValue("card", in: app), "Revolut Visa")
        attachScreenshot(named: "drilldown-category")

        // Home: a top category is This month, all cards and that category; the summary clears the category (34.6, 34.7).
        openTab("Home", in: app)
        let topCategory = element("home.category.EUR.food", in: app)
        app.scrollToElement(topCategory, in: app.scrollViews.firstMatch)
        topCategory.tap()
        waitForFilter("category", "Food", in: app)
        XCTAssertEqual(filterValue("card", in: app), "All cards")
        XCTAssertEqual(filterValue("period", in: app), "This month")
        openTab("Home", in: app)
        let summary = element("home.summary.EUR", in: app)
        app.scrollToElement(summary, in: app.scrollViews.firstMatch, direction: .up)
        summary.tap()
        waitForFilter("category", "All categories", in: app)
    }

    /// Brings an Insights row on screen, clear of the navigation bar, and taps it.
    @MainActor
    private func tapInsights(_ target: XCUIElement, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let scroll = app.scrollViews.firstMatch
        app.scrollToElement(target, in: scroll, file: file, line: line)
        app.revealBelowNavigationBar(target, in: scroll, file: file, line: line)
        target.tap()
    }

    @MainActor
    private func insightsCard(_ name: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'insights.card.' AND label CONTAINS %@", name)).firstMatch
    }

    @MainActor
    private func filterValue(_ name: String, in app: XCUIApplication) -> String? {
        overviewFilter(name, in: app).value as? String
    }

    @MainActor
    private func waitForFilter(_ name: String, _ value: String, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let deadline = Date().addingTimeInterval(15)
        while filterValue(name, in: app) != value && Date() < deadline { Thread.sleep(forTimeInterval: 0.25) }
        XCTAssertEqual(filterValue(name, in: app), value, "The \(name) filter", file: file, line: line)
    }

    /// The search field shows its prompt as its value while empty, so an empty search reads as the prompt or "".
    @MainActor
    private func waitForValue(of field: XCUIElement, _ value: String, file: StaticString = #filePath, line: UInt = #line) {
        func current() -> String {
            let text = field.value as? String ?? ""
            return text == field.placeholderValue ? "" : text
        }
        let deadline = Date().addingTimeInterval(15)
        while current() != value && Date() < deadline { Thread.sleep(forTimeInterval: 0.25) }
        XCTAssertEqual(current(), value, "The search", file: file, line: line)
    }
}
