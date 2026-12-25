import XCTest

/// Requirements 14.3 to 14.7 and 14.11 on screen. `-tapspend.uiTest.seed insights` stores five EUR
/// expenses (Groceries 30.00 and 12.50, Food 20.00, Transport 10.00 and a pending 7.50), one USD
/// expense of 25.00, and a pending payment with no amount (see `InsightsFixture`).
final class InsightsUITests: TapSpendUITestCase {
    @MainActor
    func testEachCurrencyHasItsTotalAndBreakdowns() {
        let app = launchInsightsTab()
        guard waitForPickerElement("insights.section.EUR", in: app, "The insights did not appear") else { return }
        XCTAssertTrue(element("insights.section.USD", in: app).waitForExistence(timeout: 10), "There is no USD section")
        // The seed stores its payments one by one, so each total is waited for. The payment without an amount is not counted.
        waitForLabel("insights.total.EUR", containing: ["80.00", "5 expenses"], in: app)
        waitForLabel("insights.total.USD", containing: ["25.00", "1 expense"], in: app)
        waitForLabel("insights.category.groceries", containing: ["Groceries", "42.50", "2 expenses"], in: app)
        waitForLabel("insights.category.uncategorized", containing: ["Uncategorized", "7.50", "1 expense"], in: app)
        waitForLabel("insights.card.unknown", containing: ["Unknown card", "10.00", "1 expense"], in: app)
        let revolut = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH 'insights.card.' AND label BEGINSWITH 'Revolut Visa, '")).firstMatch
        XCTAssertTrue(revolut.waitForExistence(timeout: 10), "There is no row for the Revolut Visa card")
        XCTAssertTrue(revolut.label.contains("50.00"), "The Revolut Visa row reads \(revolut.label)")
        XCTAssertFalse(element("overview.empty", in: app).exists, "The empty state shows with data")
        attachScreenshot(named: "insights")
    }
}
