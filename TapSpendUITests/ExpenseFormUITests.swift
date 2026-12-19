import XCTest
/// Requirements 12.1, 12.3 and 12.4 on screen: Home's + opens the manual expense form, which keeps Save off
/// until the amount and category are valid, stores the expense and closes. The stored expense is read from
/// the Debug-only `diagnostics.expenses` line (there is no history screen yet). Edit and delete are covered
/// by the form model's tests until the history list opens `AppRoute.editExpense`.
final class ExpenseFormUITests: TapSpendUITestCase {
    @MainActor
    private func openForm() -> XCUIApplication {
        let app = launchApp(completedOnboardingSteps: 5, extraArguments: ["-tapspend.uiTest.expenseDiagnostics", "YES"])
        let add = app.buttons["shell.add"]
        XCTAssertTrue(add.waitForExistence(timeout: 10), "Home shows no Add button")
        add.tap()
        XCTAssertTrue(element("expense.form", in: app).waitForExistence(timeout: 10), "The form did not open")
        return app
    }
    @MainActor
    private func waitForFormToClose(in app: XCUIApplication, timeout: TimeInterval = 10, file: StaticString = #filePath, line: UInt = #line) {
        let form = element("expense.form", in: app)
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: form)
        if XCTWaiter().wait(for: [gone], timeout: timeout) != .completed {
            attachScreenshot(named: "form-did-not-close")
            XCTFail("The form did not close within \(Int(timeout)) s", file: file, line: line)
        }
    }
    /// Waits until the diagnostics line contains `text`, and fails with what it says instead.
    @MainActor
    private func assertStore(contains text: String, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let summary = element("diagnostics.expenses", in: app)
        XCTAssertTrue(summary.waitForExistence(timeout: 10), "There is no diagnostics line", file: file, line: line)
        let matches = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", text), object: summary)
        if XCTWaiter().wait(for: [matches], timeout: 10) != .completed {
            XCTFail("Expected the store to contain \"\(text)\" but it says \"\(summary.label)\"", file: file, line: line)
        }
    }
    @MainActor
    func testAddingAnExpenseStoresItAndClosesTheForm() {
        let app = openForm()
        let save = app.buttons["expense.form.save"]
        XCTAssertFalse(save.isEnabled, "Save is on for an empty form")
        enterText("12.50", into: app.textFields["expense.form.amount"])
        XCTAssertFalse(save.isEnabled, "Save is on without a category")
        let food = app.buttons["expense.form.category.food"]
        app.scrollToElement(food, in: app.collectionViews.firstMatch)
        food.tap()
        XCTAssertTrue(save.isEnabled, "Save is off with an amount and a category")
        save.tap()
        waitForFormToClose(in: app)
        assertStore(contains: "expenses=1; 12.5 EUR manual filed", in: app)
    }
    @MainActor
    func testAnInvalidAmountOrAMissingCategoryShowsAMessageAndKeepsSaveOff() {
        let app = openForm()
        let save = app.buttons["expense.form.save"]
        let amount = app.textFields["expense.form.amount"]
        enterText("0", into: amount)
        let message = element("expense.form.amountMessage", in: app)
        XCTAssertTrue(message.waitForExistence(timeout: 10), "A zero amount shows no message")
        XCTAssertEqual(message.label, "The amount must be greater than zero.")
        XCTAssertFalse(save.isEnabled)
        enterText("5", replacing: "0", into: amount)
        XCTAssertTrue(element("expense.form.categoryMessage", in: app).waitForExistence(timeout: 10), "A missing category shows no message")
        XCTAssertFalse(message.exists, "The amount message stayed after the amount was fixed")
        XCTAssertFalse(save.isEnabled)
    }
    @MainActor
    func testClosingAFormWithTypedValuesAsksBeforeDiscardingThem() {
        let app = openForm()
        enterText("7", into: app.textFields["expense.form.amount"])
        app.buttons["expense.form.cancel"].tap()
        let discard = app.confirmationButton("expense.form.discard.confirm")
        XCTAssertTrue(discard.waitForExistence(timeout: 10), "Closing a changed form did not ask")
        discard.tap()
        waitForFormToClose(in: app)
        assertStore(contains: "expenses=0", in: app)
    }
}
