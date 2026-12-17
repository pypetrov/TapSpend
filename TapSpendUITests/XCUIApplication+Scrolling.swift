import XCTest

extension XCUIApplication {
    /// Swipes up on `container` until `element` exists and is hittable. A lazy list only builds
    /// the rows near the screen, so a row far down is not in the accessibility tree until then.
    /// Fails the test, with the element named, if it is not reached within `maxSwipes`.
    @MainActor
    func scrollToElement(
        _ element: XCUIElement,
        in container: XCUIElement,
        maxSwipes: Int = 15,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        var swipes = 0
        while !(element.exists && element.isHittable) && swipes < maxSwipes {
            container.swipeUp()
            swipes += 1
        }
        XCTAssertTrue(
            element.exists && element.isHittable,
            "\(element) not reachable after \(swipes) swipes",
            file: file, line: line
        )
    }
}
