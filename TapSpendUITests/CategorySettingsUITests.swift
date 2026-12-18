import XCTest

/// Requirements 2.2, 2.5 and 2.6 on screen: the category list in Settings.
final class CategorySettingsUITests: TapSpendUITestCase {
    /// Requirements 2.2, 2.5 and 2.6: add a custom category, rename it, then archive it from the
    /// Settings list. The name is unique per run because the simulator keeps the app's store.
    @MainActor
    func testCategoriesCanBeAddedRenamedAndArchived() {
        let app = launchApp(completedOnboardingSteps: 5)
        let name = "UI \(UUID().uuidString.prefix(6))"
        let renamed = name + " 2"
        openSettingsRow("settings.categories", in: app)
        XCTAssertTrue(element("category.list", in: app).waitForExistence(timeout: 10))
        app.buttons["category.list.add"].tap()
        enterText(name, into: app.textFields["category.form.name"])
        app.buttons["category.form.save"].tap()
        let row = categoryRow(named: name, in: app)
        XCTAssertTrue(row.waitForExistence(timeout: 10), "Added category is not listed")
        row.tap()
        enterText(renamed, replacing: name, into: app.textFields["category.form.name"])
        app.buttons["category.form.save"].tap()
        let renamedRow = categoryRow(named: renamed, in: app)
        XCTAssertTrue(renamedRow.waitForExistence(timeout: 10), "Renamed category is not listed")
        XCTAssertFalse(categoryRow(named: name, in: app).exists)
        renamedRow.swipeLeft()
        app.buttons["category.action.archive"].tap()
        // An archived category is offered Restore instead of Archive.
        // The archived section is last, below the built-in rows, so the row is scrolled into view.
        let archivedRow = categoryRow(named: renamed, in: app)
        app.scrollToElement(archivedRow, in: element("category.list", in: app))
        archivedRow.swipeLeft()
        XCTAssertTrue(app.buttons["category.action.restore"].waitForExistence(timeout: 10), "Category was not archived")
    }

    private func categoryRow(named name: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'category.row.' AND label == %@", name)).firstMatch
    }
}
