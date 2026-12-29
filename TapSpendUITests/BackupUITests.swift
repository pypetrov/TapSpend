import XCTest
/// Requirements 36.1, 36.5 to 36.9 and 36.16 on screen. The system file picker cannot be driven reliably, so the
/// Debug "Restore test file" row reads a built-in file (`-tapspend.uiTest.backupFixture`). The data is the insights
/// seed: seven payments on two cards.
final class BackupUITests: TapSpendUITestCase {
    @MainActor
    func testANewerFileIsRefusedAndAValidOneReplacesTheDataAfterAConfirmationWithBothCounts() {
        // A newer file: nothing is asked and the reason is shown (36.6).
        var app = openBackup(fixture: "newer")
        XCTAssertTrue(element("data.backup.last", in: app).label.contains("No backup saved yet"), "A last backup date shows before any backup")
        element("data.backup.fixture", in: app).tap()
        waitForLabel("data.backup.message", containing: ["A newer version of TapSpend made this backup"], in: app)
        XCTAssertFalse(app.confirmationButton("data.restore.confirm").exists, "A newer file asked to replace the data")
        app.terminate()

        // A valid file: the confirmation states what is here and what is in the file (36.7), then the data is replaced.
        app = openBackup(fixture: "valid")
        element("data.backup.fixture", in: app).tap()
        XCTAssertTrue(app.staticTexts["This replaces 7 payments and 2 cards on this iPhone with 3 payments and 1 card from the backup."]
            .firstMatch.waitForExistence(timeout: 10), "The confirmation does not state both counts")
        app.confirmationButton("data.restore.confirm").tap()
        waitForLabel("data.backup.message", containing: ["Backup restored"], in: app)
        openTab("Activity", in: app)
        XCTAssertTrue(app.staticTexts["Restored Market"].firstMatch.waitForExistence(timeout: 10), "The restored payments are not listed")
        XCTAssertFalse(app.staticTexts["Insights fixture"].firstMatch.exists, "A payment from before the restore is still listed")
    }

    @MainActor
    private func openBackup(fixture: String) -> XCUIApplication {
        let app = launchInsights(extraArguments: ["-tapspend.uiTest.backupFixture", fixture])
        openTab("Settings", in: app)
        let row = element("settings.data", in: app)
        XCTAssertTrue(row.waitForExistence(timeout: 10), "Settings has no Data management row")
        app.scrollToElement(row, in: app.collectionViews.firstMatch)
        row.tap()
        XCTAssertTrue(element("data.backup.fixture", in: app).waitForExistence(timeout: 10), "The Backup section has no test file row")
        return app
    }
}
