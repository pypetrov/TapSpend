import XCTest

/// Requirements 3.1 and 3.4 on screen: the default quick set in Settings.
final class QuickSetSettingsUITests: TapSpendUITestCase {
    /// Requirements 3.1 and 3.4: the default quick set is reached from Settings, a category is added
    /// to it and removed again. The test restores what it changed, because the simulator keeps the store.
    @MainActor
    func testDefaultQuickCategoriesCanBeEdited() {
        let app = launchApp(completedOnboardingSteps: 5)
        openSettingsRow("settings.quickCategories", in: app)
        let defaultSet = element("quickSet.overview.default", in: app)
        XCTAssertTrue(defaultSet.waitForExistence(timeout: 10))
        defaultSet.tap()
        let editor = element("quickSet.editor", in: app)
        XCTAssertTrue(editor.waitForExistence(timeout: 10))
        let pets = app.buttons["quickSet.row.pets"]
        // Put Pets in the state the test starts from: not in the set.
        app.scrollToElement(pets, in: editor)
        if pets.isSelected { toggle(pets, in: app, editor: editor) }
        toggle(pets, in: app, editor: editor)
        XCTAssertTrue(pets.isSelected, "Pets was not added to the default set")
        toggle(pets, in: app, editor: editor)
        XCTAssertFalse(pets.isSelected, "Pets was not removed from the default set")
    }

    /// Taps a row, then scrolls so the row's new position (the set is at the top) can be read.
    @MainActor
    private func toggle(_ row: XCUIElement, in app: XCUIApplication, editor: XCUIElement) {
        let wasSelected = row.isSelected
        row.tap()
        // A chosen row moves to the top section and an unchosen one to the bottom section.
        if wasSelected {
            app.scrollToElement(row, in: editor)
        } else {
            for _ in 0..<5 where !(row.exists && row.isHittable) { editor.swipeDown() }
        }
        XCTAssertTrue(row.waitForExistence(timeout: 10))
    }
}
