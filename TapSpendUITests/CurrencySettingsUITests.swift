import XCTest

/// Requirements 17.1 and 17.2 on screen: the currency screen in Settings.
final class CurrencySettingsUITests: TapSpendUITestCase {
    /// Choosing a currency marks it as the selected one, and choosing euro again restores the
    /// default. The test ends on euro, because the simulator keeps the app's preferences.
    @MainActor
    func testTheDefaultCurrencyCanBeChangedAndRestored() {
        let app = launchApp(completedOnboardingSteps: 5)
        openSettingsRow("settings.currency", in: app)
        let list = element("currency.list", in: app)
        XCTAssertTrue(list.waitForExistence(timeout: 10))
        let euro = app.buttons["currency.option.EUR"]
        let dollar = app.buttons["currency.option.USD"]
        XCTAssertTrue(euro.waitForExistence(timeout: 10), "Euro is not offered")

        euro.tap()
        XCTAssertTrue(euro.isSelected, "Euro is not marked as the default")
        app.scrollToElement(dollar, in: list)
        dollar.tap()
        XCTAssertTrue(dollar.isSelected, "US dollar is not marked as the default")
        app.scrollToElement(euro, in: list, direction: .up)
        XCTAssertFalse(euro.isSelected, "Euro is still marked as the default")
        euro.tap()
        XCTAssertTrue(euro.isSelected, "Euro was not restored")
    }
}
