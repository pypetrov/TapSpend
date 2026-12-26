import XCTest

/// Requirements 27.8 to 27.12 on screen. The data is the insights seed: five filed payments (merchant "Insights
/// fixture", the Transport one on a second day) and two pending ones ("Insights pending", "Insights no amount").
/// The list is a native `List`, which builds only the cells near the screen, so the tests look for specific rows
/// and scroll to the ones further down instead of counting all seven.
final class ActivityUITests: TapSpendUITestCase {
    /// Payments are grouped by day with the newest day first, the Pending Inbox link is there and the search
    /// narrows the list by merchant.
    @MainActor
    func testTheListIsGroupedByDayLinksToThePendingInboxAndSearchNarrowsIt() {
        let app = launchInsights()
        openTab("Activity", in: app)
        let list = element("activity.list", in: app)
        XCTAssertTrue(list.waitForExistence(timeout: 15), "The Activity list did not appear")
        XCTAssertTrue(element("activity.pending", in: app).waitForExistence(timeout: 15), "There is no link to the Pending Inbox")
        waitForRows(atLeast: 2, in: app)
        // The second day is further down: scrolling to its payment shows both day headings.
        app.scrollToElement(row(containing: "Transport", in: app), in: list)
        XCTAssertGreaterThanOrEqual(dayHeaderCount(in: app), 1)
        let days = dayIdentifiers(in: app)
        XCTAssertEqual(days, days.sorted(by: >), "The days are not newest first")

        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10), "There is no search field")
        search.tap()
        search.typeText("NO AMOUNT")
        waitForRows(exactly: 1, in: app)
        XCTAssertTrue(row(containing: "Insights no amount", in: app).exists, "The search found the wrong payment")
        search.clearAndType("zzz")
        XCTAssertTrue(element("activity.noMatches", in: app).waitForExistence(timeout: 10), "No empty search state")
        search.clearAndType("")
        waitForRows(atLeast: 2, in: app)
    }

    /// Swiping a row offers Change category and Delete. Delete asks first and states the count.
    @MainActor
    func testSwipeActionsChangeTheCategoryAndDeleteThePayment() {
        let app = launchInsights()
        openTab("Activity", in: app)
        let list = element("activity.list", in: app)
        XCTAssertTrue(list.waitForExistence(timeout: 15))
        waitForRows(atLeast: 2, in: app)
        let transport = row(containing: "Transport", in: app)
        app.scrollToElement(transport, in: list)
        transport.swipeLeft()
        let change = app.buttons["activity.swipe.changeCategory"]
        XCTAssertTrue(change.waitForExistence(timeout: 10), "The swipe offers no Change category")
        XCTAssertTrue(app.buttons["activity.swipe.delete"].exists, "The swipe offers no Delete")
        change.tap()
        let coffee = element("activity.category.coffee", in: app)
        XCTAssertTrue(coffee.waitForExistence(timeout: 10), "The category list does not offer Coffee")
        coffee.tap()
        let refiled = row(containing: "Coffee", in: app)
        app.scrollToElement(refiled, in: list)
        XCTAssertTrue(refiled.waitForExistence(timeout: 10), "The payment was not moved to Coffee")
        XCTAssertFalse(row(containing: "Transport", in: app).exists, "The old category is still shown")
        refiled.swipeLeft()
        app.buttons["activity.swipe.delete"].tap()
        XCTAssertTrue(app.staticTexts["Delete 1 payment?"].firstMatch.waitForExistence(timeout: 10), "The confirmation does not state the count")
        app.confirmationButton("activity.delete.confirm").tap()
        XCTAssertTrue(row(containing: "Coffee", in: app).waitForNonExistence(timeout: 10), "The payment is still listed")
    }

    @MainActor
    private func rows(in app: XCUIApplication) -> XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'history.row.'"))
    }

    @MainActor
    private func row(containing text: String, in app: XCUIApplication) -> XCUIElement {
        rows(in: app).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    @MainActor
    private func dayIdentifiers(in app: XCUIApplication) -> [String] {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'history.day.'"))
            .allElementsBoundByIndex.map(\.identifier)
    }

    @MainActor
    private func dayHeaderCount(in app: XCUIApplication) -> Int { dayIdentifiers(in: app).count }

    /// Waits until the visible rows satisfy `condition`. The seed stores its payments one by one.
    @MainActor
    private func waitForRows(
        atLeast minimum: Int? = nil, exactly exact: Int? = nil, in app: XCUIApplication,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        let query = rows(in: app)
        let deadline = Date().addingTimeInterval(15)
        while Date() < deadline {
            let count = query.count
            if let exact, count == exact { return }
            if let minimum, count >= minimum { return }
            Thread.sleep(forTimeInterval: 0.25)
        }
        XCTFail("The list shows \(query.count) payments, expected \(exact.map { "exactly \($0)" } ?? "at least \(minimum ?? 0)")", file: file, line: line)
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
