import XCTest

extension XCUIApplication {
    /// Which way the content moves to reveal more of it.
    enum ScrollDirection {
        /// Swipes up to reach rows further down the list.
        case down
        /// Swipes down to get back to rows nearer the top.
        case up
    }

    /// Swipes `container` until `element` exists and is hittable. A lazy list only builds
    /// the rows near the screen, so a row far away is not in the accessibility tree until then.
    /// Fails the test, with the element named, if it is not reached within `maxSwipes`.
    @MainActor
    func scrollToElement(
        _ element: XCUIElement,
        in container: XCUIElement,
        direction: ScrollDirection = .down,
        maxSwipes: Int = 15,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        var swipes = 0
        while !(element.exists && element.isHittable) && swipes < maxSwipes {
            switch direction {
            case .down: container.swipeUp()
            case .up: container.swipeDown()
            }
            swipes += 1
        }
        XCTAssertTrue(
            element.exists && element.isHittable,
            "\(element) not reachable after \(swipes) swipes",
            file: file, line: line
        )
    }
}
