import XCTest

/// The screenshot tour in light mode at the default text size. See `runScreenshotTour(in:)`.
final class ScreenshotTourLightUITests: TapSpendUITestCase {
    @MainActor
    func testTourInLightModeAtDefaultSize() {
        runScreenshotTour(in: .lightDefaultSize)
    }
}
