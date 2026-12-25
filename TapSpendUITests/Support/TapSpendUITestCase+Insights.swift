import XCTest

extension TapSpendUITestCase {
    /// Starts the app past onboarding with the Overview's insights data stored (see `InsightsFixture`).
    @MainActor
    func launchInsights(extraArguments: [String] = []) -> XCUIApplication {
        launchApp(completedOnboardingSteps: 5, extraArguments: ["-tapspend.uiTest.seed", "insights"] + extraArguments)
    }

    /// The same seed, with the Insights tab selected.
    @MainActor
    func launchInsightsTab(extraArguments: [String] = []) -> XCUIApplication {
        let app = launchInsights(extraArguments: extraArguments)
        openTab("Insights", in: app)
        return app
    }

    /// Waits until the element has every part in its label, and fails with what it says instead.
    @MainActor
    func waitForLabel(
        _ identifier: String, containing parts: [String], in app: XCUIApplication, timeout: TimeInterval = 15,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        let target = element(identifier, in: app)
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if target.exists, parts.allSatisfy({ target.label.contains($0) }) { return }
            Thread.sleep(forTimeInterval: 0.25)
        }
        XCTFail("\(identifier) \(target.exists ? "reads \"\(target.label)\"" : "is not shown"), expected \(parts)", file: file, line: line)
    }
    /// An Overview filter menu: `period`, `card` or `category`.
    @MainActor
    func overviewFilter(_ name: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "overview.filter.\(name)").firstMatch
    }
    /// Brings a filter menu on screen. At large text sizes the row scrolls sideways, so the menu can sit off
    /// screen to the right: the row is scrolled into view first, then swiped until the menu can be tapped.
    @MainActor
    func revealFilterMenu(_ menu: XCUIElement, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let row = element("overview.filter", in: app)
        app.scrollToElement(row, in: app.scrollViews.firstMatch, direction: .up, file: file, line: line)
        var swipes = 0
        while !(menu.exists && menu.isHittable) && swipes < 6 {
            // A menu scrolled out on the left needs the row dragged right; one out on the right, left.
            if menu.exists && menu.frame.minX < row.frame.minX { row.swipeRight() } else { row.swipeLeft() }
            swipes += 1
        }
    }
    /// Opens an Overview filter menu and taps one of its items by title. The menu button is first
    /// brought clear of the navigation bar, where a tap on it would otherwise hit the bar.
    @MainActor
    func chooseFilterItem(
        _ title: String, from menu: XCUIElement, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line
    ) {
        revealFilterMenu(menu, in: app, file: file, line: line)
        app.revealBelowNavigationBar(menu, in: app.scrollViews.firstMatch, file: file, line: line)
        menu.tap()
        let item = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", title)).firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 10), "The menu has no item \(title)", file: file, line: line)
        item.tap()
    }
    /// The history's day headings, top to bottom, as `history.day.<yyyy-mm-dd>` identifiers.
    @MainActor
    func historyDayIdentifiers(in app: XCUIApplication) -> [String] {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'history.day.'"))
            .allElementsBoundByIndex.map(\.identifier)
    }
    /// The first history row whose label contains `text`, such as an amount.
    @MainActor
    func historyRow(containing text: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH 'history.row.' AND label CONTAINS %@", text)).firstMatch
    }
}
