import XCTest

/// Requirements 8.4, 24.5 to 24.9, 24.13 and 24.14 on screen: the card list and card sheet in
/// Settings, the merge into another card, and the sheet's link to the card's quick categories (4.1).
/// The cards come from the insights seed: "Revolut Visa" with four payments and "UBB Mastercard" with two.
final class CardSettingsUITests: TapSpendUITestCase {
    private let revolut = "Revolut Visa"
    private let ubb = "UBB Mastercard"

    /// Requirements 8.4, 24.5 and 24.14: the list shows each card's Wallet names and payment count and
    /// the note about identical names. Editing changes only the display name; the Wallet name is listed read-only.
    @MainActor
    func testCardListShowsCountsAndTheDisplayNameCanBeChanged() {
        let app = launchInsights()
        let list = openCards(in: app)
        XCTAssertTrue(element("card.list.note", in: app).waitForExistence(timeout: 10), "The same-name note is missing")
        let row = cardRow(named: revolut, in: app)
        app.scrollToElement(row, in: list)
        waitForValue(of: row, "\(revolut), 4 payments")
        waitForValue(of: cardRow(named: ubb, in: app), "\(ubb), 2 payments")
        row.tap()
        XCTAssertTrue(element("card.form", in: app).waitForExistence(timeout: 10))
        XCTAssertTrue(element("card.form.walletName", in: app).waitForExistence(timeout: 10), "The Wallet name is not listed")
        XCTAssertFalse(app.textFields["card.form.walletName"].exists, "The Wallet name is editable")
        // The field starts with the display name, so typing appends the suffix.
        enterText(" renamed", into: app.textFields["card.form.displayName"])
        app.buttons["card.form.save"].tap()
        let renamed = cardRow(named: revolut + " renamed", in: app)
        app.scrollToElement(renamed, in: list)
        XCTAssertFalse(cardRow(named: revolut, in: app).exists, "The old display name is still listed")
        waitForValue(of: renamed, "\(revolut), 4 payments")
    }

    /// Requirements 24.7 to 24.9: merging asks with the count of payments that move, then the source
    /// is gone and the target holds both cards' payments and Wallet names under its own name.
    @MainActor
    func testMergingACardIntoAnotherMovesItsPaymentsAndWalletNames() {
        let app = launchInsights()
        let list = openCards(in: app)
        let source = cardRow(named: ubb, in: app)
        app.scrollToElement(source, in: list)
        waitForValue(of: source, "\(ubb), 2 payments")
        source.tap()
        let form = element("card.form", in: app)
        XCTAssertTrue(form.waitForExistence(timeout: 10))
        let merge = element("card.form.merge", in: app)
        app.scrollToElement(merge, in: form)
        merge.tap()
        XCTAssertTrue(element("card.merge", in: app).waitForExistence(timeout: 10))
        let target = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'card.merge.target.' AND label == %@", revolut)).firstMatch
        XCTAssertTrue(target.waitForExistence(timeout: 10), "\(revolut) is not offered as a target")
        target.tap()
        let message = "Move 2 payments and the Wallet name “\(ubb)” to \(revolut)?"
        XCTAssertTrue(app.staticTexts[message].firstMatch.waitForExistence(timeout: 10), "The confirmation does not say what moves")
        app.confirmationButton("card.merge.confirm").tap()
        XCTAssertTrue(list.waitForExistence(timeout: 10))
        let kept = cardRow(named: revolut, in: app)
        app.scrollToElement(kept, in: list)
        waitForValue(of: kept, "\(revolut), \(ubb), 6 payments")
        XCTAssertFalse(cardRow(named: ubb, in: app).exists, "The merged card is still listed")
    }

    /// Requirements 4.1 and 4.2: a card's sheet links to its quick categories, which for a card
    /// without its own set show the default set with the option to customize it.
    @MainActor
    func testCardSheetLinksToTheCardsQuickCategories() {
        let app = launchInsights()
        let list = openCards(in: app)
        let row = cardRow(named: revolut, in: app)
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

    /// Requirements 25.6, 25.7 and 25.13: deleting a card asks with the number of payments that lose it,
    /// then the card is gone and the other card stays.
    @MainActor
    func testDeletingACardStatesItsPaymentsAndRemovesIt() {
        let app = launchInsights()
        let list = openCards(in: app)
        let row = cardRow(named: ubb, in: app)
        app.scrollToElement(row, in: list)
        waitForValue(of: row, "\(ubb), 2 payments")
        row.tap()
        let form = element("card.form", in: app)
        XCTAssertTrue(form.waitForExistence(timeout: 10))
        let delete = element("card.form.delete", in: app)
        app.scrollToElement(delete, in: form)
        delete.tap()
        let message = "Its 2 payments stay in your history as Unknown card. Its Wallet names and quick categories are removed."
        XCTAssertTrue(app.staticTexts[message].firstMatch.waitForExistence(timeout: 10), "The confirmation does not state the count")
        app.confirmationButton("card.delete.confirm").tap()
        XCTAssertTrue(list.waitForExistence(timeout: 10))
        XCTAssertTrue(cardRow(named: revolut, in: app).waitForExistence(timeout: 10), "The other card is gone")
        XCTAssertTrue(cardRow(named: ubb, in: app).waitForNonExistence(timeout: 10), "The deleted card is still listed")
    }

    /// Requirement 24.13: with no card, the page explains that cards appear after the first payment.
    @MainActor
    func testWithoutCardsThePageExplainsWhereCardsComeFrom() {
        let app = launchApp(completedOnboardingSteps: 5)
        _ = openCards(in: app)
        XCTAssertTrue(element("card.list.empty", in: app).waitForExistence(timeout: 10), "The empty explanation is missing")
        XCTAssertTrue(element("card.list.note", in: app).exists, "The same-name note is missing")
    }

    /// Opens Settings > Cards. Returns the card list.
    @MainActor
    private func openCards(in app: XCUIApplication) -> XCUIElement {
        openSettingsRow("settings.cards", in: app)
        let list = element("card.list", in: app)
        XCTAssertTrue(list.waitForExistence(timeout: 10))
        return list
    }

    /// Waits until the row's value is `expected`: the seed stores its payments one by one, and the list follows the store.
    @MainActor
    private func waitForValue(of row: XCUIElement, _ expected: String, file: StaticString = #filePath, line: UInt = #line) {
        let deadline = Date().addingTimeInterval(15)
        while Date() < deadline {
            if row.exists, row.value as? String == expected { return }
            Thread.sleep(forTimeInterval: 0.25)
        }
        XCTFail("The card row \(row.exists ? "reads \"\(row.value as? String ?? "")\"" : "is not shown"), expected \"\(expected)\"", file: file, line: line)
    }

    private func cardRow(named name: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'card.row.' AND label == %@", name)).firstMatch
    }
}
