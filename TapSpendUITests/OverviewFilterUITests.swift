import XCTest

/// Requirements 13.1, 13.9 and 14.1 on screen: the Overview's filter menus. A reversed custom range keeps the
/// previous period and shows a message, and a card can be chosen. The `severalPending` fixture
/// registers the card "Revolut Visa".
final class OverviewFilterUITests: TapSpendUITestCase {
    @MainActor
    func testReversedCustomDatesKeepThePeriodAndACardCanBeChosen() {
        let app = launchOverview()
        let period = filter("period", in: app)
        let card = filter("card", in: app)
        XCTAssertEqual(period.value as? String, "This month", "The Overview does not start on This month")
        XCTAssertEqual(card.value as? String, "All cards")
        XCTAssertEqual(filter("category", in: app).value as? String, "All categories")

        choose("Last month", from: period, in: app)
        XCTAssertEqual(period.value as? String, "Last month")

        // `-tapspend.uiTest.customRange reversed` opens the sheet from today back to yesterday.
        choose("Custom range", from: period, in: app)
        XCTAssertTrue(element("overview.filter.custom", in: app).waitForExistence(timeout: 10), "The custom range sheet did not open")
        app.buttons["overview.filter.custom.apply"].tap()
        let message = element("overview.filter.custom.message", in: app)
        XCTAssertTrue(message.waitForExistence(timeout: 10), "No message for a reversed range")
        XCTAssertTrue(message.label.contains("start date is after the end date"), "The message reads \(message.label)")

        app.buttons["overview.filter.custom.cancel"].tap()
        XCTAssertTrue(waitForDisappearance(of: element("overview.filter.custom", in: app)), "The sheet did not close")
        XCTAssertEqual(period.value as? String, "Last month", "The reversed range changed the period")

        choose("Revolut Visa", from: card, in: app)
        XCTAssertEqual(card.value as? String, "Revolut Visa")
        XCTAssertEqual(period.value as? String, "Last month", "Choosing a card changed the period")
    }

    /// The Overview over the fixture's stored payments, with its picker closed.
    @MainActor
    private func launchOverview() -> XCUIApplication {
        let app = launchPicker("severalPending", extraArguments: ["-tapspend.uiTest.customRange", "reversed"])
        guard waitForPickerElement("destination.categoryPicker", in: app) else { return app }
        app.buttons["picker.skip"].tap()
        waitForPickerToClose(in: app)
        XCTAssertTrue(filter("period", in: app).waitForExistence(timeout: 10), "The Overview shows no filters")
        return app
    }

    @MainActor
    private func filter(_ name: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "overview.filter.\(name)").firstMatch
    }

    /// Opens a filter menu and taps one of its items by title.
    @MainActor
    private func choose(_ title: String, from menu: XCUIElement, in app: XCUIApplication) {
        menu.tap()
        let item = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", title)).firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 10), "The menu has no item \(title)")
        item.tap()
    }

    @MainActor
    private func waitForDisappearance(of element: XCUIElement, timeout: TimeInterval = 10) -> Bool {
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: element)
        return XCTWaiter().wait(for: [gone], timeout: timeout) == .completed
    }
}
