import XCTest

/// Requirements 33.2 to 33.8 and 33.14 on screen, over the insights seed: six payments today (five with an amount in
/// EUR or USD, and one with none), one yesterday. The chart is the Activity list's first row. Its bars are not
/// accessibility elements a test can tap, so the tests touch the plot at the bar's x position: the last bar is
/// today, the one before it yesterday, and each bar is about a plot width over the number of bars that fit.
final class ActivityChartUITests: TapSpendUITestCase {
    /// Taps select one bar or a range (tap, then tap) and a swipe still scrolls the chart and the list (task 21.4).
    @MainActor
    func testTapsSelectABarOrARangeAndSwipesStillScroll() {
        let app = launchInsights()
        openTab("Activity", in: app)
        let plot = element("activity.chart.plot", in: app)
        XCTAssertTrue(plot.waitForExistence(timeout: 20), "The Activity chart did not appear")
        attachScreenshot(named: "activity-chart")
        let chip = element("activity.chart.chip", in: app)
        XCTAssertFalse(chip.exists, "A bar is selected before any touch")

        // A tap selects the last bar, today. Tapping it again clears the selection.
        barPoint(0, in: plot).tap()
        waitForLabel("activity.chart.chip", containing: ["6 expenses"], in: app)
        let todayChip = chip.label
        attachScreenshot(named: "activity-chart-tap")
        barPoint(0, in: plot).tap()
        waitForAbsence(of: chip, "Tapping the selected bar again did not clear the selection")

        // Yesterday's bar, then today's, selects both days. A tap inside the range clears it.
        barPoint(1, in: plot).tap()
        waitForLabel("activity.chart.chip", containing: ["1 expense"], in: app)
        barPoint(0, in: plot).tap()
        waitForLabel("activity.chart.chip", containing: ["7 expenses"], in: app)
        attachScreenshot(named: "activity-chart-range")
        barPoint(1, in: plot).tap()
        waitForAbsence(of: chip, "A tap inside the range did not clear it")
        // The clear button clears too.
        barPoint(0, in: plot).tap()
        waitForLabel("activity.chart.chip", containing: ["6 expenses"], in: app)
        app.buttons["activity.chart.clear"].tap()
        waitForAbsence(of: chip, "The clear button did not clear the selection")

        // A swipe along the chart scrolls it and selects nothing: the last bar shown is now an earlier day.
        plot.swipeRight()
        XCTAssertFalse(chip.exists, "A swipe selected a bar")
        barPoint(0, in: plot).tap()
        waitForLabel("activity.chart.chip", containing: ["expenses"], in: app)
        XCTAssertNotEqual(chip.label, todayChip, "The chart did not scroll: the last bar is still today")
        attachScreenshot(named: "activity-chart-scrolled")
        app.buttons["activity.chart.clear"].tap()
        waitForAbsence(of: chip, "The clear button did not clear the selection")

        // A vertical swipe that starts on the chart scrolls the list, not the chart.
        let top = plot.frame.minY
        plot.swipeUp()
        // The lazy list may drop the chart row once it is off screen, which also shows the list scrolled.
        XCTAssertTrue(!plot.exists || plot.frame.minY < top - 20, "A vertical swipe on the chart did not scroll the list")
    }

    /// The point of the bar `back` bars before the last one shown, in the plot's own coordinates.
    @MainActor
    private func barPoint(_ back: Int, in plot: XCUIElement) -> XCUICoordinate {
        let width = plot.frame.width
        // At the default text size a day bar needs about 28 points.
        let bars = max(Int(width / 28), 1)
        let barWidth = width / CGFloat(bars)
        let x = (width - barWidth * (CGFloat(back) + 0.5)) / width
        return plot.coordinate(withNormalizedOffset: CGVector(dx: x, dy: 0.4))
    }

    @MainActor
    private func waitForAbsence(of element: XCUIElement, _ message: String, file: StaticString = #filePath, line: UInt = #line) {
        let deadline = Date().addingTimeInterval(10)
        while element.exists && Date() < deadline { Thread.sleep(forTimeInterval: 0.25) }
        XCTAssertFalse(element.exists, message, file: file, line: line)
    }
}
