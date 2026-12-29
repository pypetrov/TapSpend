import XCTest

/// The screenshot tour: every onboarding step, every Settings screen and the category picker
/// (requirements 1.1, 1.7, 1.8, 5.1, 10 and 13 to 14), captured in one `ScreenshotConfiguration`.
/// The screenshots are attachments that CI exports as PNGs (`scripts/ci/export-screenshots.sh`).
/// The tour asserts only that each screen opens; what the screens look like is reviewed by eye.
///
/// Each configuration runs as its own test class, and CI gives each class its own shard and Simulator
/// (`scripts/ci/ui-test-shards.sh`). A tour relaunches the app about twelve times; run back to back
/// on one Simulator, the second tour hit "Failed to terminate" hangs of about 70 s in CI runs
/// 50392047044 and 50477492580, at different steps (a picker step, then the last onboarding step) and
/// with no app-side cause. The Simulator slows down over a long session, so each tour starts fresh.
/// A profile that expires in 30 hours, so Home shows the reinstall reminder and Settings the expiry row.
private let tourSigningArguments = ["-tapspend.uiTest.signingProfile", "30"]

extension TapSpendUITestCase {
    @MainActor
    func runScreenshotTour(in configuration: ScreenshotConfiguration) {
        apply(configuration)
        captureOnboardingSteps(in: configuration)
        let app = launchApp(completedOnboardingSteps: 5, extraArguments: configuration.launchArguments + tourSigningArguments)
        XCTAssertTrue(app.buttons["shell.add"].waitForExistence(timeout: 10), "Home is not shown")
        XCTAssertTrue(element("overview.signingReminder", in: app).waitForExistence(timeout: 10), "Home shows no reinstall reminder")
        captureScreen("home", in: configuration)
        // At accessibility text sizes the setup reminder fills the screen and pushes the reinstall reminder below it.
        if configuration.contentSizeCategory != nil { captureSigningBanner(in: app, configuration) }
        openTab("Settings", in: app)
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
        open("settings.cards", "card.list",
             screen: "cards", in: app, configuration)
        open("settings.currency", "currency.list", screen: "currency", in: app, configuration)
        open("settings.automationGuide", "automation.guide", screen: "automation-guide", in: app, configuration) {
            self.captureGuidePagesAndAdvancedNote(named: "automation-guide", in: app, configuration)
        }
        // Data management with the Backup section first, then scrolled to the deletion and reset rows.
        open("settings.data", "data.screen", screen: "data-management", in: app, configuration) {
            app.swipeUp()
            self.captureScreen("data-management-2", in: configuration)
        }
        captureSigningRow(in: app, configuration)
        app.terminate()
        captureInsights(in: configuration)
        capturePendingInbox(in: configuration)
        captureEmptyCaptureWarning(in: configuration)
        captureExpenseForm(in: configuration)
        capturePickers(in: configuration)
        captureTypeSpecimen(in: configuration)
    }
    /// Every Text_Role on the Debug type specimen, from the top and scrolled down (requirement 37).
    @MainActor
    func captureTypeSpecimen(in configuration: ScreenshotConfiguration) {
        let app = launchApp(completedOnboardingSteps: 5,
                            extraArguments: ["-tapspend.uiTest.typeSpecimen", "YES"] + configuration.launchArguments)
        XCTAssertTrue(element("typeSpecimen", in: app).waitForExistence(timeout: 10), "The type specimen is not shown")
        captureScreen("type-specimen", in: configuration)
        app.swipeUp()
        captureScreen("type-specimen-2", in: configuration)
        app.terminate()
    }
    /// Home scrolled until the reinstall reminder is whole on screen.
    @MainActor
    fileprivate func captureSigningBanner(in app: XCUIApplication, _ configuration: ScreenshotConfiguration) {
        app.scrollViews.firstMatch.swipeUp()
        captureScreen("home-signing", in: configuration)
        app.scrollViews.firstMatch.swipeDown()
    }
    /// The Settings list scrolled to the expiry row, which sits below the other sections.
    @MainActor
    fileprivate func captureSigningRow(in app: XCUIApplication, _ configuration: ScreenshotConfiguration) {
        let row = element("settings.signingExpiry", in: app)
        app.scrollToElement(row, in: settingsList(in: app))
        captureScreen("settings-signing", in: configuration)
    }
    /// Home after an automated capture that carried no payment details, above the reinstall reminder: the warning
    /// replaces the setup reminder that the first screenshot shows.
    @MainActor
    fileprivate func captureEmptyCaptureWarning(in configuration: ScreenshotConfiguration) {
        let extra = ["-tapspend.uiTest.lastCapture", "empty"] + configuration.launchArguments + tourSigningArguments
        let app = launchApp(completedOnboardingSteps: 5, extraArguments: extra)
        XCTAssertTrue(element("overview.emptyCaptureWarning", in: app).waitForExistence(timeout: 10), "Home shows no empty-capture warning")
        captureScreen("home-empty-capture", in: configuration)
        app.terminate()
    }
    /// The manual expense form, empty and then filled in with an amount and a category.
    @MainActor
    fileprivate func captureExpenseForm(in configuration: ScreenshotConfiguration) {
        let app = launchApp(completedOnboardingSteps: 5, extraArguments: configuration.launchArguments)
        openExpenseForm(in: app)
        captureScreen("expense-form-empty", in: configuration)
        enterText("12.50", into: app.textFields["expense.form.amount"])
        chooseExpenseCategory("food", in: app)
        captureScreen("expense-form-filled", in: configuration)
        app.terminate()
    }
    /// The Overview with insights data in two currencies, from the top and then scrolled down page by page,
    /// so the totals and every breakdown row can be checked for clipping at any text size.
    @MainActor
    fileprivate func captureInsights(in configuration: ScreenshotConfiguration) {
        let app = launchInsights(extraArguments: configuration.launchArguments)
        waitForLabel("home.summary.EUR", containing: ["80.00"], in: app)
        captureScreen("home-summary", in: configuration)
        app.scrollViews.firstMatch.swipeUp()
        captureScreen("home-recent", in: configuration)
        openTab("Insights", in: app)
        guard waitForPickerElement("insights.section.USD", in: app, "The insights did not appear") else { return }
        waitForLabel("insights.total.EUR", containing: ["80.00", "5 expenses"], in: app)
        captureScreen("insights", in: configuration)
        let pages = configuration.contentSizeCategory == nil ? 2 : 4
        for page in 1...pages {
            app.scrollViews.firstMatch.swipeUp()
            captureScreen("insights-\(page)", in: configuration)
        }
        captureChartHistoryAndEmptyState(in: app, configuration)
        app.terminate()
    }
    /// The EUR chart, the top of the history, and the empty state of a filter nothing matches (the
    /// seed stores no Coffee expense). The pages above show them in passing; these name them.
    @MainActor
    fileprivate func captureChartHistoryAndEmptyState(in app: XCUIApplication, _ configuration: ScreenshotConfiguration) {
        let scroll = app.scrollViews.firstMatch
        app.revealBelowNavigationBar(element("insights.chart.EUR", in: app), in: scroll)
        captureScreen("insights-chart", in: configuration)
        // The payment list is the Activity tab's: one screenshot of its top and one scrolled to the second day.
        openTab("Activity", in: app)
        XCTAssertTrue(element("activity.list", in: app).waitForExistence(timeout: 10), "The Activity list did not appear")
        captureScreen("activity", in: configuration)
        let transport = historyRow(containing: "Transport", in: app)
        app.scrollToElement(transport, in: element("activity.list", in: app))
        captureScreen("activity-second-day", in: configuration)
        openTab("Insights", in: app)
        let category = overviewFilter("category", in: app)
        chooseFilterItem("Coffee", from: category, in: app)
        XCTAssertTrue(element("overview.empty", in: app).waitForExistence(timeout: 10), "The empty state did not show")
        captureScreen("insights-empty", in: configuration)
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
        openTab("Activity", in: app)
        captureOverviewFilters(in: app, configuration)
        openTab("Home", in: app)
        banner.tap()
        XCTAssertTrue(element("pending.list", in: app).waitForExistence(timeout: 10), "The Pending Inbox did not open")
        captureScreen("pending-inbox", in: configuration)
        app.terminate()
    }
    /// The Overview's filter bar menus and the custom range sheet. The fixture's card is registered, so the card menu lists it.
    /// Each menu closes by choosing the item that is already selected.
    @MainActor
    fileprivate func captureOverviewFilters(in app: XCUIApplication, _ configuration: ScreenshotConfiguration) {
        let menus = [("period", "This month", "overview-period-menu"), ("card", "All cards", "overview-card-menu"),
                     ("category", "All categories", "overview-category-menu")]
        for (name, selected, screen) in menus {
            let menu = app.descendants(matching: .any).matching(identifier: "overview.filter.\(name)").firstMatch
            XCTAssertTrue(menu.waitForExistence(timeout: 10), "The \(name) filter is not shown")
            revealFilterMenu(menu, in: app)
            menu.tap()
            let item = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", selected)).firstMatch
            XCTAssertTrue(item.waitForExistence(timeout: 10), "The \(name) menu did not open")
            captureScreen(screen, in: configuration)
            item.tap()
        }
        let period = app.descendants(matching: .any).matching(identifier: "overview.filter.period").firstMatch
        revealFilterMenu(period, in: app)
        period.tap()
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Custom range")).firstMatch.tap()
        XCTAssertTrue(element("overview.filter.custom", in: app).waitForExistence(timeout: 10), "The custom range sheet did not open")
        captureScreen("overview-custom-range", in: configuration)
        app.buttons["overview.filter.custom.cancel"].tap()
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

    /// One launch per step, starting at the privacy summary and ending at App Lock. The notifications step
    /// shows its refused state, because `launchApp` answers the permission request without the system alert
    /// (`deniedNotificationPermission`); an alert left up would cover the next launch's screen.
    @MainActor
    fileprivate func captureOnboardingSteps(in configuration: ScreenshotConfiguration) {
        let steps = ["privacy", "quickCategories", "notifications", "automationGuide", "appLock"]
        for (completed, step) in steps.enumerated() {
            let app = launchApp(completedOnboardingSteps: completed, extraArguments: configuration.launchArguments)
            XCTAssertTrue(onboardingStep(step, in: app).waitForExistence(timeout: 10), "\(step) is not shown")
            let screen = "onboarding-\(completed + 1)-\(step)"
            captureScreen(screen, in: configuration)
            if step == "automationGuide" { captureGuidePagesAndAdvancedNote(named: screen, in: app, configuration) }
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

    /// The rest of the Automation Guide, page by page down to Open Shortcuts, and then the advanced note
    /// expanded. The guide is longer than the screen, more so at accessibility text sizes.
    @MainActor
    fileprivate func captureGuidePagesAndAdvancedNote(named screen: String, in app: XCUIApplication, _ configuration: ScreenshotConfiguration) {
        let openShortcuts = app.buttons["automation.openShortcuts"]
        var page = 0
        while !openShortcuts.isHittable && page < 10 {
            app.scrollViews.firstMatch.swipeUp()
            page += 1
            captureScreen("\(screen)-\(page)", in: configuration)
        }
        expandAdvancedAutomationNote(in: app)
        app.scrollViews.firstMatch.swipeUp()
        captureScreen("\(screen)-advanced", in: configuration)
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
