import XCTest
/// Requirements 12.1, 12.3 and 12.4 on screen: Home's + opens the manual expense form, which keeps Save off
/// until the amount and category are valid, stores the expense and closes. The stored expense is read from
/// the Debug-only `diagnostics.expenses` line (there is no history screen yet). Edit and delete are on screen
/// in `ExpenseEditUITests`.
final class ExpenseFormUITests: TapSpendUITestCase {
    @MainActor
    private func openForm() -> XCUIApplication {
        let app = launchApp(completedOnboardingSteps: 5, extraArguments: ["-tapspend.uiTest.expenseDiagnostics", "YES"])
        openExpenseForm(in: app)
        return app
    }
    @MainActor
    func testAddingAnExpenseStoresItAndClosesTheForm() {
        let app = openForm()
        let save = app.buttons["expense.form.save"]
        XCTAssertFalse(save.isEnabled, "Save is on for an empty form")
        enterText("12.50", into: app.textFields["expense.form.amount"])
        XCTAssertFalse(save.isEnabled, "Save is on without a category")
        chooseExpenseCategory("food", in: app)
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
