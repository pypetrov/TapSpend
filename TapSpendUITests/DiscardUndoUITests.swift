import XCTest

/// Requirements 10.11 to 10.14 on screen: Skip closes the picker and the payment stays pending;
/// Discard asks for confirmation, deletes the payment and offers Undo on Home, and Undo brings the
/// payment back (the Undo window itself is tested with a controlled clock in the unit tests).
final class DiscardUndoUITests: TapSpendUITestCase {
    @MainActor
    func testSkipClosesThePickerAndTheCountStaysOnHome() {
        let app = launchPicker("fourTiles")
        guard waitForPickerElement("destination.categoryPicker", in: app) else { return }
        let skip = app.buttons["picker.skip"]
        XCTAssertTrue(skip.waitForExistence(timeout: 10), "Skip is not shown")
        skip.tap()
        waitForPickerToClose(in: app)
        XCTAssertTrue(element("overview.pending", in: app).waitForExistence(timeout: 10), "The skipped payment is not pending")
        XCTAssertFalse(element("undo.banner", in: app).exists, "Skip offered Undo")
    }

    @MainActor
    func testDiscardAsksThenDeletesAndUndoBringsThePaymentBack() {
        // A slow runner can take longer than the real 5-second window between two steps.
        let app = launchPicker("fourTiles", extraArguments: ["-tapspend.uiTest.undoSeconds", "120"])
        guard waitForPickerElement("destination.categoryPicker", in: app) else { return }
        let discard = app.buttons["picker.discard"]
        XCTAssertTrue(discard.waitForExistence(timeout: 10), "Discard is not shown")
        discard.tap()
        // Nothing is deleted until the user confirms.
        let confirm = app.confirmationButton("picker.discard.confirm")
        XCTAssertTrue(confirm.waitForExistence(timeout: 10), "The discard was not confirmed first")
        XCTAssertTrue(element("destination.categoryPicker", in: app).exists)
        confirm.tap()
        waitForPickerToClose(in: app)
        // Undo is on offer on Home right away, and the payment no longer counts.
        let undo = app.buttons["undo.action"]
        XCTAssertTrue(undo.waitForExistence(timeout: 10), "Undo was not offered")
        XCTAssertFalse(element("overview.pending", in: app).exists, "Home still counts the discarded payment")
        undo.tap()
        XCTAssertTrue(element("overview.pending", in: app).waitForExistence(timeout: 10), "Undo did not bring the payment back")
        XCTAssertFalse(element("undo.banner", in: app).waitForExistence(timeout: 2), "Undo is still offered")
    }
}
