import XCTest
extension TapSpendUITestCase {
    /// The title of the Automation Guide's advanced same-name note. Its identifier can be reported by the
    /// disclosure button and by the title text inside it, so the first match is used.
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
        note.tap()
        XCTAssertTrue(advancedAutomationNoteDetail(in: app).waitForExistence(timeout: 10), "The advanced note did not expand")
    }
}
