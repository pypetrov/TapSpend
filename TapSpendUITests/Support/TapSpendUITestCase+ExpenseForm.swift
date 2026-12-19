import XCTest
/// Steps through the manual expense form, shared by its UI tests and the screenshot tour.
extension TapSpendUITestCase {
    /// Taps Home's + and waits for the form.
    @MainActor
    func openExpenseForm(in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let add = app.buttons["shell.add"]
        XCTAssertTrue(add.waitForExistence(timeout: 10), "Home shows no Add button", file: file, line: line)
        add.tap()
        XCTAssertTrue(element("expense.form", in: app).waitForExistence(timeout: 10), "The form did not open", file: file, line: line)
    }
    /// Chooses a category row such as `food`. The decimal keyboard has no return key and covers the lower
    /// rows, so the form is first dragged up a little, which puts the keyboard away (`scrollDismissesKeyboard`).
    /// A short drag, not a swipe: a swipe can carry the row past the top, and a downward one pulls at the sheet.
    @MainActor
    func chooseExpenseCategory(_ key: String, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let form = app.collectionViews.firstMatch
        let start = form.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: form.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4)))
        let row = app.buttons["expense.form.category.\(key)"]
        app.scrollToElement(row, in: form, file: file, line: line)
        row.tap()
        let selected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isSelected == true"), object: row)
        XCTAssertEqual(XCTWaiter().wait(for: [selected], timeout: 5), .completed, "\(key) was not chosen", file: file, line: line)
    }
}
