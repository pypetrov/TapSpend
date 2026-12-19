import XCTest
/// Requirements 12.5 and 12.6 on screen: a stored expense opens in the manual expense form (the
/// `editFiled` fixture opens `AppRoute.editExpense`, as the history list will), a saved change is
/// stored, and a confirmed delete removes the expense. The store is read from the Debug-only
/// `diagnostics.expenses` line.
final class ExpenseEditUITests: TapSpendUITestCase {
    /// The fixture's expense as the diagnostics line words it: amount, currency, source, state, merchant.
    private let original = "12.5 EUR automated filed Edit Cafe"

    @MainActor
    private func openStoredExpense() -> XCUIApplication? {
        let app = launchPicker("editFiled", extraArguments: ["-tapspend.uiTest.expenseDiagnostics", "YES"])
        guard waitForPickerElement("expense.form", in: app, "The edit form did not open") else { return nil }
        assertStore(contains: original, in: app)
        return app
    }

    @MainActor
    func testEditingTheAmountAndSavingStoresTheChange() {
        guard let app = openStoredExpense() else { return }
        let amount = app.textFields["expense.form.amount"]
        XCTAssertTrue(amount.waitForExistence(timeout: 10))
        // The stored 12.5 shows in the device's number format.
        let shown = amount.value as? String ?? ""
        XCTAssertTrue(["12.50", "12,50"].contains(shown), "The form shows the amount as \"\(shown)\"")
        enterText("20", replacing: shown, into: amount)
        app.buttons["expense.form.save"].tap()
        waitForFormToClose(in: app)
        assertStore(contains: "20 EUR automated filed Edit Cafe", in: app)
        assertStore(contains: original, isPresent: false, in: app)
    }

    @MainActor
    func testDeletingAsksThenRemovesTheExpense() {
        guard let app = openStoredExpense() else { return }
        let delete = app.buttons["expense.form.delete"]
        app.scrollToElement(delete, in: app.collectionViews.firstMatch)
        delete.tap()
        // Nothing is deleted until the user confirms.
        let confirm = app.confirmationButton("expense.form.delete.confirm")
        XCTAssertTrue(confirm.waitForExistence(timeout: 10), "The delete was not confirmed first")
        assertStore(contains: original, in: app)
        confirm.tap()
        waitForFormToClose(in: app)
        assertStore(contains: "Edit Cafe", isPresent: false, in: app)
    }
}
