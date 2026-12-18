import XCTest

final class LaunchTests: XCTestCase {
    /// Requirements 1.1 and 1.8 on a clean install: onboarding opens at the privacy summary, and
    /// after the app is closed part-way it resumes at the first step that is not done.
    @MainActor
    func testFirstLaunchShowsOnboardingAndResumesAfterRelaunch() {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(step("privacy", in: app).waitForExistence(timeout: 10))

        app.buttons["onboarding.primary"].tap()
        XCTAssertTrue(step("quickCategories", in: app).waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["quickSet.row.groceries"].waitForExistence(timeout: 10))

        app.terminate()
        app.launch()
        XCTAssertTrue(step("quickCategories", in: app).waitForExistence(timeout: 10))
        XCTAssertFalse(step("privacy", in: app).exists)
    }

    /// Requirements 5.1, 5.2, 5.4 and 5.6: the automation step shows the guide with Open Shortcuts.
    @MainActor
    func testAutomationStepShowsTheGuide() {
        let app = launchApp(completedOnboardingSteps: 3)
        XCTAssertTrue(step("automationGuide", in: app).waitForExistence(timeout: 10))
        XCTAssertTrue(app.descendants(matching: .any)["automation.guide"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["automation.step.mapping"].exists)
        XCTAssertTrue(app.buttons["automation.openShortcuts"].exists)
    }

    /// Requirements 5.4, 5.5 and 5.6: with no capture yet Home shows the reminder, which opens the
    /// guide, and Settings opens the same guide and shows that nothing was captured yet.
    @MainActor
    func testHomeReminderAndSettingsShowTheSameGuide() {
        let app = launchApp(completedOnboardingSteps: 5)

        app.buttons["shell.settings"].tap()
        let lastCapture = app.descendants(matching: .any)["settings.lastCapture"]
        XCTAssertTrue(lastCapture.waitForExistence(timeout: 10))
        XCTAssertTrue(lastCapture.label.contains("None yet"), "Last capture row: \(lastCapture.label)")
        app.descendants(matching: .any)["settings.automationGuide"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["automation.guide"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.descendants(matching: .any)["automation.step.mapping"].exists)
        app.terminate()

        let home = launchApp(completedOnboardingSteps: 5)
        let reminder = home.buttons["overview.setupReminder"]
        XCTAssertTrue(reminder.waitForExistence(timeout: 10))
        reminder.tap()
        XCTAssertTrue(home.descendants(matching: .any)["automation.guide"].waitForExistence(timeout: 10))
    }

    /// Requirements 2.2, 2.5 and 2.6: add a custom category, rename it, then archive it from the
    /// Settings list. The name is unique per run because the simulator keeps the app's store.
    @MainActor
    func testCategoriesCanBeAddedRenamedAndArchived() {
        let app = launchApp(completedOnboardingSteps: 5)
        let name = "UI \(UUID().uuidString.prefix(6))"
        let renamed = name + " 2"
        app.buttons["shell.settings"].tap()
        app.descendants(matching: .any)["settings.categories"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["category.list"].waitForExistence(timeout: 10))

        app.buttons["category.list.add"].tap()
        enterName(name, in: app)
        app.buttons["category.form.save"].tap()
        let row = categoryRow(named: name, in: app)
        XCTAssertTrue(row.waitForExistence(timeout: 10), "Added category is not listed")

        row.tap()
        enterName(renamed, replacing: name, in: app)
        app.buttons["category.form.save"].tap()
        let renamedRow = categoryRow(named: renamed, in: app)
        XCTAssertTrue(renamedRow.waitForExistence(timeout: 10), "Renamed category is not listed")
        XCTAssertFalse(categoryRow(named: name, in: app).exists)

        renamedRow.swipeLeft()
        app.buttons["category.action.archive"].tap()
        // An archived category is offered Restore instead of Archive.
        // The archived section is last, below the built-in rows, so the row is scrolled into view.
        let archivedRow = categoryRow(named: renamed, in: app)
        app.scrollToElement(archivedRow, in: app.descendants(matching: .any)["category.list"])
        archivedRow.swipeLeft()
        XCTAssertTrue(app.buttons["category.action.restore"].waitForExistence(timeout: 10), "Category was not archived")
    }

    /// Requirements 8.4, 8.6 and 8.7: add a card by Wallet name, see it listed, then change only its
    /// display name. The Wallet name is shown read-only. Names are unique per run because the
    /// simulator keeps the app's store.
    @MainActor
    func testCardCanBeAddedAndItsDisplayNameChanged() {
        let app = launchApp(completedOnboardingSteps: 5)
        let walletName = "UI Card \(UUID().uuidString.prefix(6))"
        let displayName = walletName + " renamed"
        app.buttons["shell.settings"].tap()
        app.descendants(matching: .any)["settings.cards"].tap()
        let list = app.descendants(matching: .any)["card.list"]
        XCTAssertTrue(list.waitForExistence(timeout: 10))
        app.buttons["card.list.add"].tap()
        enterText(walletName, into: app.textFields["card.form.walletName"])
        app.buttons["card.form.save"].tap()
        let row = cardRow(named: walletName, in: app)
        app.scrollToElement(row, in: list)
        row.tap()
        // The Wallet name is fixed once the card exists.
        XCTAssertTrue(app.descendants(matching: .any)["card.form.walletName.readonly"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.textFields["card.form.walletName"].exists)
        // The field starts with the Wallet name, so typing appends the suffix.
        enterText(" renamed", into: app.textFields["card.form.displayName"])
        app.buttons["card.form.save"].tap()
        let renamedRow = cardRow(named: displayName, in: app)
        app.scrollToElement(renamedRow, in: list)
        XCTAssertFalse(cardRow(named: walletName, in: app).exists, "The old display name is still listed")
        XCTAssertEqual(renamedRow.value as? String, walletName, "The Wallet name changed")
    }

    /// Requirements 3.1 and 3.4: the default quick set is reached from Settings, a category is added
    /// to it and removed again. The test restores what it changed, because the simulator keeps the store.
    @MainActor
    func testDefaultQuickCategoriesCanBeEdited() {
        let app = launchApp(completedOnboardingSteps: 5)
        app.buttons["shell.settings"].tap()
        app.descendants(matching: .any)["settings.quickCategories"].tap()
        let defaultSet = app.descendants(matching: .any)["quickSet.overview.default"]
        XCTAssertTrue(defaultSet.waitForExistence(timeout: 10))
        defaultSet.tap()
        let editor = app.descendants(matching: .any)["quickSet.editor"]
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
    private func categoryRow(named name: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'category.row.' AND label == %@", name)).firstMatch
    }

    private func enterName(_ name: String, replacing old: String = "", in app: XCUIApplication) {
        enterText(name, replacing: old, into: app.textFields["category.form.name"])
    }

    private func enterText(_ text: String, replacing old: String = "", into field: XCUIElement) {
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        // Tapping the right edge puts the cursor after the existing text.
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        if !old.isEmpty {
            field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count))
        }
        field.typeText(text)
    }

    private func cardRow(named name: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'card.row.' AND label == %@", name)).firstMatch
    }

    /// Starts the app with its saved state set through launch arguments, which act as defaults for
    /// this launch only. A UI test owns the state it asserts on, whatever the simulator's app
    /// already stored: the onboarding step is the test's starting point, and an empty capture time
    /// is not a date, so the app sees "no automated capture yet".
    @MainActor
    private func launchApp(completedOnboardingSteps: Int) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "-tapspend.onboarding.completedStep", String(completedOnboardingSteps),
            "-tapspend.lastAutomatedCapture", "",
        ]
        app.launch()
        return app
    }

    private func step(_ name: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["onboarding.\(name)"]
    }
}
