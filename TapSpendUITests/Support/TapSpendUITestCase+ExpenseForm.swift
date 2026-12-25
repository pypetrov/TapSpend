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
        // Inside the form's own container, because a list behind the sheet (Activity) is a collection view too.
        let scoped = element("expense.form", in: app).collectionViews.firstMatch
        let form = scoped.exists ? scoped : app.collectionViews.firstMatch
        let start = form.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: form.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4)))
        let row = app.buttons["expense.form.category.\(key)"]
        app.scrollToElement(row, in: form, file: file, line: line)
        row.tap()
        let selected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isSelected == true"), object: row)
        XCTAssertEqual(XCTWaiter().wait(for: [selected], timeout: 5), .completed, "\(key) was not chosen", file: file, line: line)
    }
    /// Waits for the expense form to go away; keeps a screenshot when it does not.
    @MainActor
    func waitForFormToClose(in app: XCUIApplication, timeout: TimeInterval = 10, file: StaticString = #filePath, line: UInt = #line) {
        let form = element("expense.form", in: app)
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: form)
        if XCTWaiter().wait(for: [gone], timeout: timeout) != .completed {
            attachScreenshot(named: "form-did-not-close")
            XCTFail("The form did not close within \(Int(timeout)) s", file: file, line: line)
        }
    }
    /// Waits until the Debug-only diagnostics line (`-tapspend.uiTest.expenseDiagnostics YES`) contains
    /// `text`, or does not contain it when `isPresent` is false, and fails with what the line says instead.
    @MainActor
    func assertStore(
        contains text: String, isPresent: Bool = true, in app: XCUIApplication,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        let summary = element("diagnostics.expenses", in: app)
        XCTAssertTrue(summary.waitForExistence(timeout: 10), "There is no diagnostics line", file: file, line: line)
        let format = isPresent ? "label CONTAINS %@" : "NOT (label CONTAINS %@)"
        let matches = XCTNSPredicateExpectation(predicate: NSPredicate(format: format, text), object: summary)
        if XCTWaiter().wait(for: [matches], timeout: 10) != .completed {
            XCTFail(
                "Expected the store \(isPresent ? "to contain" : "not to contain") \"\(text)\" but it says \"\(summary.label)\"",
                file: file, line: line)
        }
    }
}
