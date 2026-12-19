import XCTest

/// The screenshot tour in dark mode at an accessibility text size. See `runScreenshotTour(in:)`.
final class ScreenshotTourDarkUITests: TapSpendUITestCase {
    @MainActor
    func testTourInDarkModeAtAccessibilityXL() {
        runScreenshotTour(in: .darkAccessibilityXL)
    }
}
