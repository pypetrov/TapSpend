import XCTest

/// Requirements 8.4, 8.6 and 8.7 on screen: the card list and card sheet in Settings, and the
/// sheet's link to the card's quick categories (requirement 4.1).
final class CardSettingsUITests: TapSpendUITestCase {
    /// Requirements 8.4, 8.6 and 8.7: add a card by Wallet name, see it listed, then change only its
    /// display name. The Wallet name is shown read-only. Names are unique per run because the
    /// simulator keeps the app's store.
    @MainActor
    func testCardCanBeAddedAndItsDisplayNameChanged() {
        let app = launchApp(completedOnboardingSteps: 5)
        let walletName = uniqueWalletName()
        let displayName = walletName + " renamed"
        let list = addCard(walletName, in: app)
        let row = cardRow(named: walletName, in: app)
        app.scrollToElement(row, in: list)
        row.tap()
        // The Wallet name is fixed once the card exists.
        XCTAssertTrue(element("card.form.walletName.readonly", in: app).waitForExistence(timeout: 10))
        XCTAssertFalse(app.textFields["card.form.walletName"].exists)
        // The field starts with the Wallet name, so typing appends the suffix.
        enterText(" renamed", into: app.textFields["card.form.displayName"])
        app.buttons["card.form.save"].tap()
        let renamedRow = cardRow(named: displayName, in: app)
        app.scrollToElement(renamedRow, in: list)
        XCTAssertFalse(cardRow(named: walletName, in: app).exists, "The old display name is still listed")
        XCTAssertEqual(renamedRow.value as? String, walletName, "The Wallet name changed")
    }

    /// Requirements 4.1 and 4.2: a registered card's sheet links to its quick categories, which for
    /// a card without its own set show the default set with the option to customize it.
    @MainActor
    func testCardSheetLinksToTheCardsQuickCategories() {
        let app = launchApp(completedOnboardingSteps: 5)
        let walletName = uniqueWalletName()
        let list = addCard(walletName, in: app)
        let row = cardRow(named: walletName, in: app)
        app.scrollToElement(row, in: list)
        row.tap()
        let form = element("card.form", in: app)
        XCTAssertTrue(form.waitForExistence(timeout: 10))
        let link = element("card.form.quickCategories", in: app)
        app.scrollToElement(link, in: form)
        link.tap()
        XCTAssertTrue(element("quickSet.editor", in: app).waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["quickSet.customize"].waitForExistence(timeout: 10), "The card does not fall back to the default set")
    }

    /// A Wallet name that is unique per run, because the simulator keeps the app's store.
    private func uniqueWalletName() -> String { "UI Card \(UUID().uuidString.prefix(6))" }

    /// Opens Settings > Cards and registers a card by Wallet name. Returns the card list.
    @MainActor
    private func addCard(_ walletName: String, in app: XCUIApplication) -> XCUIElement {
        openSettingsRow("settings.cards", in: app)
        let list = element("card.list", in: app)
        XCTAssertTrue(list.waitForExistence(timeout: 10))
        app.buttons["card.list.add"].tap()
        enterText(walletName, into: app.textFields["card.form.walletName"])
        app.buttons["card.form.save"].tap()
        return list
    }

    private func cardRow(named name: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'card.row.' AND label == %@", name)).firstMatch
    }
}
