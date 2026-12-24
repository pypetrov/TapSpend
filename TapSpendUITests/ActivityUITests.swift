import XCTest

/// Requirements 27.8 to 27.12 on screen. The data is the insights seed: five filed payments (merchant "Insights
/// fixture", the last one on a second day) and two pending ones ("Insights pending", "Insights no amount").
final class ActivityUITests: TapSpendUITestCase {
    /// The list groups the payments by day and shows the Pending Inbox link; the search narrows it by merchant.
    @MainActor
    func testTheListIsGroupedByDayLinksToThePendingInboxAndSearchNarrowsIt() {
        let app = launchInsights()
        openTab("Activity", in: app)
        XCTAssertTrue(element("activity.list", in: app).waitForExistence(timeout: 15), "The Activity list did not appear")
        waitForRows(7, in: app)
        XCTAssertEqual(dayHeaderCount(in: app), 2, "The payments are not in two day sections")
        let link = element("activity.pending", in: app)
        XCTAssertTrue(link.waitForExistence(timeout: 10), "There is no link to the Pending Inbox")
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10), "There is no search field")
        search.tap()
        search.typeText("FIXTURE")
        waitForRows(5, in: app)
        search.clearAndType("zzz")
        XCTAssertTrue(element("activity.noMatches", in: app).waitForExistence(timeout: 10), "No empty search state")
        search.clearAndType("")
        waitForRows(7, in: app)
    }

    /// Swiping a row offers Delete, with a confirmation that states the count, and Change category.
    @MainActor
    func testSwipeActionsDeleteAndChangeTheCategory() {
        let app = launchInsights()
        openTab("Activity", in: app)
        XCTAssertTrue(element("activity.list", in: app).waitForExistence(timeout: 15))
        waitForRows(7, in: app)
        let transport = rows(in: app).matching(NSPredicate(format: "label CONTAINS 'Transport'")).firstMatch
        XCTAssertTrue(transport.waitForExistence(timeout: 10), "The Transport payment is not listed")
        transport.swipeLeft()
        let change = app.buttons["activity.swipe.changeCategory"]
        XCTAssertTrue(change.waitForExistence(timeout: 10), "The swipe offers no Change category")
        XCTAssertTrue(app.buttons["activity.swipe.delete"].exists, "The swipe offers no Delete")
        change.tap()
        let coffee = element("activity.category.coffee", in: app)
        XCTAssertTrue(coffee.waitForExistence(timeout: 10), "The category list does not offer Coffee")
        coffee.tap()
        let refiled = rows(in: app).matching(NSPredicate(format: "label CONTAINS 'Coffee'")).firstMatch
        XCTAssertTrue(refiled.waitForExistence(timeout: 10), "The payment was not moved to Coffee")
        refiled.swipeLeft()
        app.buttons["activity.swipe.delete"].tap()
        XCTAssertTrue(app.staticTexts["Delete 1 payment?"].firstMatch.waitForExistence(timeout: 10), "The confirmation does not state the count")
        app.confirmationButton("activity.delete.confirm").tap()
        waitForRows(6, in: app)
    }

    @MainActor
    private func rows(in app: XCUIApplication) -> XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'history.row.'"))
    }

    @MainActor
    private func dayHeaderCount(in app: XCUIApplication) -> Int {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'history.day.'")).count
    }

    /// Waits until exactly `expected` payments are listed. The seed stores them one by one.
    @MainActor
    private func waitForRows(_ expected: Int, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let query = rows(in: app)
        let deadline = Date().addingTimeInterval(15)
        while Date() < deadline {
            if query.count == expected { return }
            Thread.sleep(forTimeInterval: 0.25)
        }
        XCTFail("Expected \(expected) payments, found \(query.count)", file: file, line: line)
    }
}

private extension XCUIElement {
    /// Replaces the text of a search field.
    func clearAndType(_ text: String) {
        tap()
        if let current = value as? String, !current.isEmpty, current != "Search merchants" {
            typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count))
        }
        if !text.isEmpty { typeText(text) }
    }
}
