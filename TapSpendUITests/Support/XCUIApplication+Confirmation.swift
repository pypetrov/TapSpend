import XCTest
extension XCUIApplication {
    /// The button with this identifier in a confirmation dialog. Newer iOS versions expose the
    /// button twice, nested at the same frame, with the same identifier and label, so a lookup
    /// by label or a plain identifier subscript matches two elements and a tap fails as ambiguous.
    /// The first match is the button either way.
    @MainActor
    func confirmationButton(_ identifier: String) -> XCUIElement {
        buttons.matching(identifier: identifier).firstMatch
    }
}
