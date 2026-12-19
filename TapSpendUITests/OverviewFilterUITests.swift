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

        // The sheet starts on today for both dates; an end day before today is a reversed range.
        choose("Custom range", from: period, in: app)
        XCTAssertTrue(element("overview.filter.custom", in: app).waitForExistence(timeout: 10), "The custom range sheet did not open")
        reverseTheDates(in: app)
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
    func launchOverview() -> XCUIApplication {
        let app = launchPicker("severalPending")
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

    /// Moves one date so the start is after the end: the end to the 1st of this month, or the
    /// start to the 2nd when today is the 1st.
    @MainActor
    private func reverseTheDates(in app: XCUIApplication) {
        let today = Calendar.current.component(.day, from: Date())
        if today >= 2 {
            pickDay(1, with: "overview.filter.custom.end", in: app)
        } else {
            pickDay(2, with: "overview.filter.custom.start", in: app)
        }
    }

    /// Opens a date picker's calendar, taps a day of the month it shows and closes the calendar. The
    /// calendar opens as a popover that covers the sheet, so it is closed through its dismiss region;
    /// the tap is repeated if the calendar was still animating in and did not take it.
    @MainActor
    private func pickDay(_ day: Int, with identifier: String, in app: XCUIApplication) {
        let picker = element(identifier, in: app)
        let calendar = Calendar.current
        let month = calendar.monthSymbols[calendar.component(.month, from: Date()) - 1]
        // The calendar's days read "Tuesday, March 3" (or "Today, Tuesday, March 3").
        let dayButton = app.buttons.matching(NSPredicate(format: "label MATCHES %@", "(.*, )?\(month) \(day)")).firstMatch
        let dismiss = app.buttons["PopoverDismissRegion"].firstMatch
        let before = pickerValue(of: picker)
        var picked = false
        for _ in 0..<3 where !picked {
            picker.tap()
            XCTAssertTrue(dayButton.waitForExistence(timeout: 10), "The calendar shows no day \(month) \(day)")
            waitUntilHittable(dayButton)
            dayButton.tap()
            // The region covers the whole screen, its centre included, which is on the calendar: tap near the top.
            if dismiss.waitForExistence(timeout: 3) { dismiss.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.06)).tap() }
            XCTAssertTrue(waitForDisappearance(of: dayButton), "The calendar did not close")
            picked = pickerValue(of: picker) != before
        }
        XCTAssertTrue(picked, "The date picker still reads \(before) after choosing \(month) \(day)")
    }

    /// The date a compact date picker shows, such as "Dec 1, 2026": the value of the picker's child.
    @MainActor
    private func pickerValue(of picker: XCUIElement) -> String {
        picker.descendants(matching: .any).matching(NSPredicate(format: "label == 'Date Picker'")).firstMatch.value as? String ?? ""
    }

    @MainActor
    private func waitUntilHittable(_ element: XCUIElement, timeout: TimeInterval = 5) {
        let hittable = XCTNSPredicateExpectation(predicate: NSPredicate(format: "hittable == true"), object: element)
        _ = XCTWaiter().wait(for: [hittable], timeout: timeout)
    }

    @MainActor
    private func waitForDisappearance(of element: XCUIElement, timeout: TimeInterval = 10) -> Bool {
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: element)
        return XCTWaiter().wait(for: [gone], timeout: timeout) == .completed
    }
}
