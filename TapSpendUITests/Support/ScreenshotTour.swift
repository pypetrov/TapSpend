import XCTest

/// The screenshot tour: every onboarding step, every Settings screen and the category picker
/// (requirements 1.1, 1.7, 1.8, 5.1 and 10), captured in one `ScreenshotConfiguration`.
/// The screenshots are attachments that CI exports as PNGs (`scripts/ci/export-screenshots.sh`).
/// The tour asserts only that each screen opens; what the screens look like is reviewed by eye.
///
/// Each configuration runs as its own test class, and CI gives each class its own shard and Simulator
/// (`scripts/ci/ui-test-shards.sh`). A tour relaunches the app about twelve times; run back to back
/// on one Simulator, the second tour hit "Failed to terminate" hangs of about 70 s in CI runs
/// 50392047044 and 50477492580, at different steps (a picker step, then the last onboarding step) and
/// with no app-side cause. The Simulator slows down over a long session, so each tour starts fresh.
extension TapSpendUITestCase {
    @MainActor
    func runScreenshotTour(in configuration: ScreenshotConfiguration) {
        apply(configuration)
        captureOnboardingSteps(in: configuration)
        let app = launchApp(completedOnboardingSteps: 5, extraArguments: configuration.launchArguments)
        XCTAssertTrue(app.buttons["shell.settings"].waitForExistence(timeout: 10), "Home is not shown")
        captureScreen("home", in: configuration)
        app.buttons["shell.settings"].tap()
        let settings = settingsList(in: app)
        XCTAssertTrue(settings.waitForExistence(timeout: 10))
        captureScreen("settings", in: configuration)

        open("settings.categories", "category.list", form: ("category.list.add", "category.form", "category.form.cancel"),
             screen: "categories", in: app, configuration)
        open("settings.quickCategories", "quickSet.overview", screen: "quick-categories", in: app, configuration) {
            self.element("quickSet.overview.default", in: app).tap()
            XCTAssertTrue(self.element("quickSet.editor", in: app).waitForExistence(timeout: 10))
            self.captureScreen("quick-categories-editor", in: configuration)
            self.goBack(in: app)
        }
        open("settings.cards", "card.list", form: ("card.list.add", "card.form", "card.form.cancel"),
             screen: "cards", in: app, configuration)
        open("settings.currency", "currency.list", screen: "currency", in: app, configuration)
        open("settings.automationGuide", "automation.guide", screen: "automation-guide", in: app, configuration)
        app.terminate()
        capturePendingInbox(in: configuration)
        captureExpenseForm(in: configuration)
        capturePickers(in: configuration)
    }
    /// The manual expense form, empty and then filled in with an amount and a category.
    @MainActor
    fileprivate func captureExpenseForm(in configuration: ScreenshotConfiguration) {
        let app = launchApp(completedOnboardingSteps: 5, extraArguments: configuration.launchArguments)
        let add = app.buttons["shell.add"]
        XCTAssertTrue(add.waitForExistence(timeout: 10), "Home shows no Add button")
        add.tap()
        XCTAssertTrue(element("expense.form", in: app).waitForExistence(timeout: 10), "The expense form did not open")
        captureScreen("expense-form-empty", in: configuration)
        enterText("12.50", into: app.textFields["expense.form.amount"])
        let food = app.buttons["expense.form.category.food"]
        app.scrollToElement(food, in: app.collectionViews.firstMatch)
        food.tap()
        captureScreen("expense-form-filled", in: configuration)
        app.terminate()
    }
    /// Home with the pending banner, then the Pending Inbox with four payments, one of them with no
    /// amount and one with no card. The fixture opens the newest payment's picker, which Skip closes.
    @MainActor
    fileprivate func capturePendingInbox(in configuration: ScreenshotConfiguration) {
        let app = launchPicker("severalPending", extraArguments: configuration.launchArguments)
        guard waitForPickerElement("picker.tiles", in: app, "the pending picker did not open") else { return }
        app.buttons["picker.skip"].tap()
        waitForPickerToClose(in: app)
        let banner = app.buttons["overview.pending"]
        XCTAssertTrue(banner.waitForExistence(timeout: 10), "Home shows no pending banner")
        captureScreen("home-pending", in: configuration)
        banner.tap()
        XCTAssertTrue(element("pending.list", in: app).waitForExistence(timeout: 10), "The Pending Inbox did not open")
        captureScreen("pending-inbox", in: configuration)
        app.terminate()
    }
    /// The category picker with 1, 4 and 7 tiles, and without a card, without an amount and with a
    /// duplicate warning. One launch per scenario, because the fixture stores and opens its payment at launch.
    @MainActor
    fileprivate func capturePickers(in configuration: ScreenshotConfiguration) {
        let scenarios = [
            ("oneTile", "picker-1-tile"), ("fourTiles", "picker-4-tiles"), ("sevenTiles", "picker-7-tiles"),
            ("missingCard", "picker-missing-card"), ("missingAmount", "picker-missing-amount"),
            ("duplicate", "picker-duplicate"),
        ]
        for (scenario, screen) in scenarios {
            let app = launchPicker(scenario, extraArguments: configuration.launchArguments)
            guard waitForPickerElement("picker.tiles", in: app, "\(screen) did not open") else { return }
            captureScreen(screen, in: configuration)
            // At accessibility text sizes one column of tiles runs below the screen: capture the rest too.
            if configuration.contentSizeCategory != nil {
                app.scrollViews.firstMatch.swipeUp()
                captureScreen("\(screen)-scrolled", in: configuration)
            }
            if scenario == "sevenTiles" { captureMoreCategories(in: app, configuration) }
            app.terminate()
        }
    }
    /// The expanded "More categories" list, scrolled into view.
    @MainActor
    fileprivate func captureMoreCategories(in app: XCUIApplication, _ configuration: ScreenshotConfiguration) {
        let more = app.buttons["picker.more"]
        app.scrollToElement(more, in: app.scrollViews.firstMatch)
        more.tap()
        app.scrollViews.firstMatch.swipeUp()
        captureScreen("picker-more-categories", in: configuration)
    }

    /// One launch per step, starting at the privacy summary and ending at App Lock. Launching at
    /// each step avoids the system notification prompt that tapping through the third step raises.
    @MainActor
    fileprivate func captureOnboardingSteps(in configuration: ScreenshotConfiguration) {
        let steps = ["privacy", "quickCategories", "notifications", "automationGuide", "appLock"]
        for (completed, step) in steps.enumerated() {
            let app = launchApp(completedOnboardingSteps: completed, extraArguments: configuration.launchArguments)
            XCTAssertTrue(onboardingStep(step, in: app).waitForExistence(timeout: 10), "\(step) is not shown")
            captureScreen("onboarding-\(completed + 1)-\(step)", in: configuration)
            app.terminate()
        }
    }

    /// Opens a Settings row, captures its screen, optionally also its add form and a drill-down
    /// screen (which `drillDown` must leave again), and goes back.
    @MainActor
    fileprivate func open(
        _ row: String,
        _ screenIdentifier: String,
        form: (add: String, identifier: String, cancel: String)? = nil,
        screen: String,
        in app: XCUIApplication,
        _ configuration: ScreenshotConfiguration,
        then drillDown: @MainActor () -> Void = {}
    ) {
        app.scrollToElement(element(row, in: app), in: settingsList(in: app))
        element(row, in: app).tap()
        XCTAssertTrue(element(screenIdentifier, in: app).waitForExistence(timeout: 10), "\(screen) did not open")
        captureScreen(screen, in: configuration)
        if let form {
            app.buttons[form.add].tap()
            XCTAssertTrue(element(form.identifier, in: app).waitForExistence(timeout: 10), "\(screen) form did not open")
            captureScreen("\(screen)-form", in: configuration)
            app.buttons[form.cancel].tap()
            XCTAssertTrue(element(screenIdentifier, in: app).waitForExistence(timeout: 10))
        }
        drillDown()
        goBack(in: app)
    }

    /// The Settings list, which is the first list on screen once the sheet is open.
    @MainActor
    fileprivate func settingsList(in app: XCUIApplication) -> XCUIElement {
        app.collectionViews.firstMatch
    }

    /// Taps the system back button. Recent iOS versions draw it outside the navigation bar's
    /// accessibility subtree, so it is found by its `BackButton` identifier, not through `navigationBars`.
    @MainActor
    fileprivate func goBack(in app: XCUIApplication) {
        let back = app.buttons["BackButton"]
        XCTAssertTrue(back.waitForExistence(timeout: 10), "There is no back button")
        back.tap()
    }
}
