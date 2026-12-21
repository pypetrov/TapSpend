import XCTest
extension TapSpendUITestCase {
    /// The advanced same-name note of the Automation Guide. The disclosure group may report its identifier on
    /// itself and on its button, so the first match is used.
    @MainActor
    func advancedAutomationNote(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "automation.note.sameName").firstMatch
    }
    /// The text inside the advanced note, which exists only while the note is expanded.
    @MainActor
    func advancedAutomationNoteDetail(in app: XCUIApplication) -> XCUIElement {
        element("automation.note.sameName.detail", in: app)
    }
    /// Scrolls the advanced note into view and taps its title, then waits for its text.
    @MainActor
    func expandAdvancedAutomationNote(in app: XCUIApplication) {
        let note = advancedAutomationNote(in: app)
        XCTAssertTrue(note.waitForExistence(timeout: 10), "The advanced note is missing")
        app.scrollToElement(note, in: app.scrollViews.firstMatch)
        // The title is at the leading edge of the collapsed group's header.
        note.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.1)).tap()
        XCTAssertTrue(advancedAutomationNoteDetail(in: app).waitForExistence(timeout: 10), "The advanced note did not expand")
    }
}
