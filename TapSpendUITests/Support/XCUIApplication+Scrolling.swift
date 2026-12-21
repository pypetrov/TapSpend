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
    /// Drags `container` down until the top of `element` is below the navigation bar.
    /// `scrollToElement` stops as soon as the element is hittable, and a translucent bar still lets
    /// an element behind it count as hittable, so a tap there lands on the bar and a screenshot
    /// shows the element cut off. Fails the test if the element is still not on screen afterwards.
    @MainActor
    func revealBelowNavigationBar(
        _ element: XCUIElement,
        in container: XCUIElement,
        maxDrags: Int = 12,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let bar = navigationBars.firstMatch
        let barBottom = bar.exists ? bar.frame.maxY : container.frame.minY
        for _ in 0..<maxDrags where !(element.exists && element.frame.minY >= barBottom) {
            // A short drag, not a swipe, so it does not overshoot past the element.
            let start = container.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4))
            start.press(forDuration: 0.05, thenDragTo: container.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6)))
        }
        XCTAssertTrue(element.exists && element.isHittable, "\(element) is not on screen", file: file, line: line)
    }
}
