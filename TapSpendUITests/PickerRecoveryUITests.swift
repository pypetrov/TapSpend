import XCTest
/// Requirements 10.3, 10.15 and 10.16 on screen: a payment captured without an amount or a card asks for
/// both before it is filed, and a possible duplicate shows its warning next to Discard.
final class PickerRecoveryUITests: TapSpendUITestCase {
    /// Requirements 10.15 and 23.7: the text Wallet sent is shown beside the editor until a valid amount is saved.
    @MainActor
    func testAnUnreadableAmountShowsWhatWalletSent() {
        let app = launchPicker("unreadableAmount")
        guard waitForPickerElement("destination.categoryPicker", in: app) else { return }
        let sent = element("picker.amountEntry.walletText", in: app)
        XCTAssertTrue(sent.waitForExistence(timeout: 10), "The text Wallet sent is not shown")
        XCTAssertEqual(sent.label, "Wallet sent: twelve euros")
        enterText("7.25", into: app.textFields["picker.amountEntry.field"])
        app.buttons["picker.amountEntry.save"].tap()
        XCTAssertTrue(element("picker.amountEntry", in: app).waitForNonExistence(timeout: 10), "The amount entry stayed after saving")
        XCTAssertFalse(sent.exists, "The Wallet text stayed after a valid amount was saved")
    }

    @MainActor
    func testAMissingAmountAndCardAreSuppliedBeforeTheTapThatFilesThePayment() {
        let app = launchPicker("missingAmountAndCard", extraArguments: ["-tapspend.uiTest.expenseDiagnostics", "YES"])
        guard waitForPickerElement("destination.categoryPicker", in: app) else { return }
        // Tapping a tile without an amount files nothing and says why.
        let food = app.buttons["picker.tile.food"]
        XCTAssertTrue(food.waitForExistence(timeout: 10), "The Food tile is not shown")
        food.tap()
        let required = app.descendants(matching: .any).matching(
            NSPredicate(format: "label == %@", "Enter the amount before choosing a category.")).firstMatch
        XCTAssertTrue(required.waitForExistence(timeout: 10), "No amount prompt after the tap")
        XCTAssertTrue(element("destination.categoryPicker", in: app).exists, "The picker closed without an amount")
        // The amount is saved without filing the payment.
        enterText("7.25", into: app.textFields["picker.amountEntry.field"])
        app.buttons["picker.amountEntry.save"].tap()
        XCTAssertTrue(element("picker.amountEntry", in: app).waitForNonExistence(timeout: 10), "The amount entry stayed after saving")
        XCTAssertTrue(element("destination.categoryPicker", in: app).exists, "Saving the amount closed the picker")
        // The card menu lists the registered cards; choosing one shows it on the header.
        let menu = app.buttons["picker.card.choose"]
        XCTAssertTrue(menu.waitForExistence(timeout: 10), "The picker offers no card menu")
        menu.tap()
        let revolut = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'picker.card.choice.' AND label CONTAINS 'Revolut'")).firstMatch
        XCTAssertTrue(revolut.waitForExistence(timeout: 10), "The card menu does not list Revolut Visa")
        revolut.tap()
        let card = element("picker.card", in: app)
        XCTAssertTrue(card.waitForExistence(timeout: 10), "The header shows no card after choosing one")
        XCTAssertEqual(card.label, "Revolut Visa")
        // Only the tile files the payment.
        XCTAssertTrue(element("destination.categoryPicker", in: app).exists, "Choosing a card closed the picker")
        app.buttons["picker.tile.food"].tap()
        waitForPickerToClose(in: app)
        assertStore(contains: "7.25 EUR automated filed Costa Coffee", in: app)
    }

    @MainActor
    func testADuplicateShowsItsWarningNextToDiscard() {
        let app = launchPicker("duplicate")
        guard waitForPickerElement("destination.categoryPicker", in: app) else { return }
        let warning = element("picker.duplicateWarning", in: app)
        XCTAssertTrue(warning.waitForExistence(timeout: 10), "A possible duplicate shows no warning")
        let discard = app.buttons["picker.discard"]
        XCTAssertTrue(discard.exists)
        // Next to Discard: the warning sits directly above the action bar.
        XCTAssertLessThanOrEqual(warning.frame.maxY, discard.frame.minY, "The warning is not above Discard")
        XCTAssertLessThan(discard.frame.minY - warning.frame.maxY, 60, "The warning is far from Discard")
    }
}
