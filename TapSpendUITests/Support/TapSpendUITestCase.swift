import XCTest

/// What every TapSpend UI test shares: starting the app in a known state, finding elements by
/// accessibility identifier and typing into fields.
///
/// The simulator keeps the app's data between tests, so every launch from `launchApp` starts from
/// a first-install state: saved preferences and the expense store are deleted (see
/// `UITestLaunch`). A test that relaunches the app without arguments keeps what the first launch
/// saved, which is how the resume tests work.
class TapSpendUITestCase: XCTestCase {
    /// Starts the app from a clean install with onboarding at the given step. The launch
    /// arguments are defaults for this launch only. An empty capture time is not a date, so the
    /// app sees "no automated capture yet". The notification permission is answered without the
    /// system alert (see `deniedNotificationPermission`). `extraArguments` adds to them, for
    /// example a Dynamic Type size.
    @MainActor
    func launchApp(completedOnboardingSteps: Int, extraArguments: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        // A first-install state (no capture yet), unless the test brings its own capture fixture.
        let noCapture = extraArguments.contains("-tapspend.uiTest.lastCapture") ? [] : ["-tapspend.lastAutomatedCapture", ""]
        app.launchArguments = [
            "-tapspend.uiTest.resetStore", "YES",
            "-tapspend.onboarding.completedStep", String(completedOnboardingSteps),
        ] + noCapture + Self.deniedNotificationPermission + extraArguments
        app.launch()
        return app
    }
    /// Starts the app past onboarding with a stored pending payment and its category picker open.
    /// `scenario` is one of `PickerFixture`'s names, such as `fourTiles` or `missingAmount`.
    @MainActor
    func launchPicker(_ scenario: String, extraArguments: [String] = []) -> XCUIApplication {
        launchApp(
            completedOnboardingSteps: 5,
            extraArguments: ["-tapspend.uiTest.pickerFixture", scenario] + extraArguments
        )
    }
    /// Waits for an element of the picker fixture's screen and fails the test with the fixture's own
    /// message when it reports an error (`picker.fixture.error`) or is still busy at the timeout
    /// (`picker.fixture.stage`), instead of a bare "did not open". Returns whether the element appeared.
    @MainActor
    @discardableResult
    func waitForPickerElement(
        _ identifier: String, in app: XCUIApplication, timeout: TimeInterval = 20, _ context: String = "The picker did not open",
        file: StaticString = #filePath, line: UInt = #line
    ) -> Bool {
        let target = element(identifier, in: app)
        let error = element("picker.fixture.error", in: app)
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if target.waitForExistence(timeout: 1) { return true }
            if error.exists {
                XCTFail("\(context): the fixture failed with \(error.label)", file: file, line: line)
                return false
            }
        }
        let stage = element("picker.fixture.stage", in: app)
        let progress = stage.exists ? "the fixture is still at \(stage.label)" : "the fixture reported nothing"
        XCTFail("\(context): \(progress)", file: file, line: line)
        return false
    }

    /// Waits for the category picker to go away. When it does not, fails with what the picker says it
    /// did with the last choice (`picker.choice`, Debug builds) and keeps a screenshot of the screen.
    @MainActor
    func waitForPickerToClose(
        in app: XCUIApplication, timeout: TimeInterval = 10, file: StaticString = #filePath, line: UInt = #line
    ) {
        let picker = element("destination.categoryPicker", in: app)
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: picker)
        guard XCTWaiter().wait(for: [gone], timeout: timeout) != .completed else { return }
        let choice = element("picker.choice", in: app)
        let status = choice.exists ? choice.label : "no choice was reported (the tap did not reach `choose`)"
        attachScreenshot(named: "picker-did-not-close")
        XCTFail("The picker did not close within \(Int(timeout)) s: \(status)", file: file, line: line)
    }

    /// Keeps a screenshot of the screen with the test result, whether or not the test fails.
    @MainActor
    func attachScreenshot(named name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// The element with this identifier, whatever its type.
    @MainActor
    func element(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)[identifier]
    }

    /// An onboarding step's container, such as `privacy` or `quickCategories`.
    @MainActor
    func onboardingStep(_ name: String, in app: XCUIApplication) -> XCUIElement {
        element("onboarding.\(name)", in: app)
    }

    /// Selects a tab of the tab bar by its title: Home, Activity, Insights or Settings.
    @MainActor
    func openTab(_ title: String, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let tab = app.tabBars.buttons[title]
        XCTAssertTrue(tab.waitForExistence(timeout: 10), "The tab bar has no \(title) tab", file: file, line: line)
        tab.tap()
    }

    /// Opens the Settings tab and then one of its rows, such as `settings.cards`.
    @MainActor
    func openSettingsRow(_ identifier: String, in app: XCUIApplication) {
        openTab("Settings", in: app)
        let row = element(identifier, in: app)
        XCTAssertTrue(row.waitForExistence(timeout: 10), "\(identifier) is not in Settings")
        row.tap()
    }

    /// Types into a field, after `old` text that is replaced when given.
    @MainActor
    func enterText(_ text: String, replacing old: String = "", into field: XCUIElement) {
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        // Tapping the right edge puts the cursor after the existing text. A tap that lands while the
        // sheet is still animating in does not always focus the field, and typing then fails with
        // "Neither element nor any descendant has keyboard focus", so tap again until it has focus.
        var focused = false
        for _ in 0..<4 where !focused {
            field.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
            let deadline = Date().addingTimeInterval(3)
            while !focused && Date() < deadline {
                focused = field.value(forKey: "hasKeyboardFocus") as? Bool ?? false
                if !focused { Thread.sleep(forTimeInterval: 0.1) }
            }
        }
        XCTAssertTrue(focused, "The field did not take keyboard focus")
        if !old.isEmpty {
            field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count))
        }
        field.typeText(text)
    }
}
