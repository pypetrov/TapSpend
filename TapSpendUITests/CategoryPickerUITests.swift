import XCTest
/// Requirements 10.1, 10.2, 10.4 and 10.7 on screen: a captured payment opens the full-screen
/// picker with its amount, merchant and card, and tapping a tile files the payment, closes the
/// picker and lowers the pending count on Home (requirements 10.4 to 10.6, 12.7).
final class CategoryPickerUITests: TapSpendUITestCase {
    @MainActor
    func testPickerShowsThePaymentAndTappingATileFilesIt() {
        let app = launchPicker("fourTiles")
        guard waitForPickerElement("destination.categoryPicker", in: app) else { return }
        // The header: amount, merchant and the card the payment is linked to.
        let amount = element("picker.amount", in: app)
        XCTAssertTrue(amount.waitForExistence(timeout: 10))
        XCTAssertTrue(amount.label.contains("12.50") || amount.label.contains("12,50"), "Amount shown as \(amount.label)")
        XCTAssertEqual(element("picker.merchant", in: app).label, "Costa Coffee")
        XCTAssertEqual(element("picker.card", in: app).label, "Revolut Visa")
        // The suggestion is marked, but nothing is chosen until the user taps.
        let suggested = app.buttons["picker.tile.coffee"]
        XCTAssertTrue(suggested.exists)
        XCTAssertEqual(suggested.label, "Coffee, suggested")
        XCTAssertFalse(suggested.isSelected, "The suggestion was preselected")
        let food = app.buttons["picker.tile.food"]
        XCTAssertEqual(food.label, "Food")
        XCTAssertFalse(food.isSelected)
        food.tap()
        // The picker closes and Home no longer shows the filed payment, without a relaunch.
        let pickerGone = NSPredicate(format: "exists == false")
        wait(for: [XCTNSPredicateExpectation(predicate: pickerGone, object: element("destination.categoryPicker", in: app))], timeout: 10)
        XCTAssertTrue(app.buttons["shell.settings"].waitForExistence(timeout: 10), "Home is not shown")
        XCTAssertFalse(element("overview.pending", in: app).waitForExistence(timeout: 3), "Home still counts the payment")
        // A new launch that keeps the store finds no pending payment left (requirement 10.4).
        app.terminate()
        let relaunched = XCUIApplication()
        relaunched.launchArguments = ["-tapspend.onboarding.completedStep", "5", "-tapspend.lastAutomatedCapture", ""]
        relaunched.launch()
        XCTAssertTrue(relaunched.buttons["shell.settings"].waitForExistence(timeout: 10), "Home is not shown")
        XCTAssertFalse(element("overview.pending", in: relaunched).waitForExistence(timeout: 3), "The payment is still pending")
    }
}
