import XCTest

/// Requirements 25.3, 25.4, 25.8, 25.12 and 25.13 on screen. The data is the insights seed: five filed
/// payments and two pending ones, all dated in the current month, on cards "Revolut Visa" and "UBB Mastercard".
final class DataManagementUITests: TapSpendUITestCase {
    /// Selecting payments states their count in the confirmation and removes exactly those; deleting
    /// "This month" then states what is left and empties the history.
    @MainActor
    func testSelectionAndPeriodDeletionStateCountsAndRemovePayments() {
        let app = launchInsights()
        openDataRow("data.select", in: app)
        let list = element("data.select.list", in: app)
        XCTAssertTrue(list.waitForExistence(timeout: 15), "No payments are listed")
        let rows = list.cells
        waitForCount(of: rows, 7)
        rows.element(boundBy: 0).tap()
        rows.element(boundBy: 1).tap()
        app.buttons["data.select.delete"].tap()
        XCTAssertTrue(app.staticTexts["Delete 2 payments?"].firstMatch.waitForExistence(timeout: 10), "The confirmation does not state the count")
        app.confirmationButton("data.delete.confirm").tap()
        XCTAssertTrue(element("data.result", in: app).waitForExistence(timeout: 10))
        XCTAssertEqual(element("data.result", in: app).label, "Deleted 2 payments.")
        waitForCount(of: rows, 5)
        app.buttons["BackButton"].tap()

        element("data.period", in: app).tap()
        let count = element("data.period.count", in: app)
        XCTAssertTrue(count.waitForExistence(timeout: 10))
        XCTAssertEqual(count.label, "5 payments in this period")
        app.buttons["data.period.delete"].tap()
        XCTAssertTrue(app.staticTexts["Delete 5 payments?"].firstMatch.waitForExistence(timeout: 10))
        app.confirmationButton("data.delete.confirm").tap()
        XCTAssertEqual(element("data.result", in: app).label, "Deleted 5 payments.")
        XCTAssertEqual(element("data.period.count", in: app).label, "0 payments in this period")
        XCTAssertFalse(app.buttons["data.period.delete"].isEnabled, "Delete stays enabled with nothing to delete")
    }

    /// The reset button stays disabled until RESET is typed; resetting removes the cards.
    @MainActor
    func testResetNeedsTheWordAndRemovesTheCards() {
        let app = launchInsights()
        openDataRow("data.reset", in: app)
        let button = app.buttons["data.reset.button"]
        XCTAssertTrue(button.waitForExistence(timeout: 10))
        XCTAssertFalse(button.isEnabled, "Reset is enabled before anything is typed")
        enterText("RES", into: app.textFields["data.reset.field"])
        XCTAssertFalse(button.isEnabled, "Reset is enabled for a partial word")
        enterText("ET", into: app.textFields["data.reset.field"])
        XCTAssertTrue(button.isEnabled, "Reset stays disabled after RESET is typed")
        button.tap()
        XCTAssertTrue(app.staticTexts["Reset all data?"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(
            app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'This permanently deletes 7 payments, 2 cards'")).firstMatch
                .waitForExistence(timeout: 10), "The confirmation does not state the counts")
        app.confirmationButton("data.reset.confirm").tap()
        XCTAssertTrue(element("data.result", in: app).waitForExistence(timeout: 10))
        XCTAssertEqual(element("data.result", in: app).label, "All data was reset.")
        app.buttons["BackButton"].tap()
        app.buttons["BackButton"].tap()
        element("settings.cards", in: app).tap()
        XCTAssertTrue(element("card.list.empty", in: app).waitForExistence(timeout: 10), "Cards are still listed after the reset")
    }

    @MainActor
    private func openDataRow(_ identifier: String, in app: XCUIApplication) {
        app.buttons["shell.settings"].tap()
        let row = element("settings.data", in: app)
        XCTAssertTrue(row.waitForExistence(timeout: 10), "Settings has no Data management row")
        app.scrollToElement(row, in: app.collectionViews.firstMatch)
        row.tap()
        let target = element(identifier, in: app)
        XCTAssertTrue(target.waitForExistence(timeout: 10), "\(identifier) is not on the Data management page")
        target.tap()
    }

    /// Waits until the query matches exactly `expected` elements.
    @MainActor
    private func waitForCount(of query: XCUIElementQuery, _ expected: Int, file: StaticString = #filePath, line: UInt = #line) {
        let deadline = Date().addingTimeInterval(15)
        while Date() < deadline {
            if query.count == expected { return }
            Thread.sleep(forTimeInterval: 0.25)
        }
        XCTFail("Expected \(expected) rows, found \(query.count)", file: file, line: line)
    }
}
