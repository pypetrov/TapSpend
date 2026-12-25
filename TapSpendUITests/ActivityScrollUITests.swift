import XCTest

/// Requirements 29.3 and 29.4 on screen: the Activity list over `-demoData longHistory` (1,000 payments from 1 January
/// to now, shown under "This year") scrolls without jumps or reversals. The list is dragged at a fixed distance and
/// speed; each step must move a tracked row up by about that distance, and the first visible day must never go back
/// to a newer one. The hitch metric of the same drag is measured as well and ends up in the result bundle.
final class ActivityScrollUITests: TapSpendUITestCase {
    private static let dragFraction: CGFloat = 0.35
    private static let steps = 24

    @MainActor
    private func openLongHistory() -> (app: XCUIApplication, list: XCUIElement) {
        let app = launchApp(completedOnboardingSteps: 5, extraArguments: ["-demoData", "longHistory"])
        openTab("Activity", in: app)
        let list = element("activity.list", in: app)
        XCTAssertTrue(list.waitForExistence(timeout: 20), "The Activity list did not appear")
        chooseFilterItem("This year", from: overviewFilter("period", in: app), in: app)
        let firstRow = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'history.row.'")).firstMatch
        XCTAssertTrue(firstRow.waitForExistence(timeout: 30), "The demo payments did not appear")
        return (app, list)
    }

    /// One fixed drag upwards: the same distance and speed every time, ending with a short hold so no momentum is added.
    @MainActor
    private func drag(_ list: XCUIElement) {
        let start = list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85))
        let end = list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85 - Self.dragFraction))
        start.press(forDuration: 0.1, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.4)
    }

    /// The visible payment rows with their top edge, top to bottom.
    @MainActor
    private func visibleRows(in app: XCUIApplication) -> [(id: String, minY: CGFloat)] {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'history.row.'")).allElementsBoundByIndex
            .filter { $0.exists }
            .map { ($0.identifier, $0.frame.minY) }
            .sorted { $0.minY < $1.minY }
    }

    /// The top-most visible day heading, as `yyyy-mm-dd`.
    @MainActor
    private func firstVisibleDay(in app: XCUIApplication) -> String? {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'history.day.'")).allElementsBoundByIndex
            .filter { $0.exists }
            .sorted { $0.frame.minY < $1.frame.minY }
            .first.map { String($0.identifier.dropFirst("history.day.".count)) }
    }

    @MainActor
    func testDraggingTheLongHistoryMovesSteadilyWithoutJumpsOrReversals() {
        let (app, list) = openLongHistory()
        let distance = list.frame.height * Self.dragFraction
        var deltas: [CGFloat] = []
        var days: [String] = []
        for step in 0..<Self.steps {
            let before = visibleRows(in: app).first { $0.minY > list.frame.minY + 60 && $0.minY < list.frame.maxY - 260 }
            drag(list)
            if let before, let after = app.buttons[before.id].exists ? app.buttons[before.id].frame.minY : nil {
                let delta = before.minY - after
                deltas.append(delta)
                XCTAssertGreaterThan(delta, 0, "Step \(step): the row moved down by \(-delta) while dragging up")
                XCTAssertEqual(delta, distance, accuracy: distance * 0.25, "Step \(step): the row moved \(delta) for a drag of \(distance)")
            }
            if let day = firstVisibleDay(in: app) {
                if let last = days.last { XCTAssertLessThanOrEqual(day, last, "Step \(step): the first day went back from \(last) to \(day)") }
                days.append(day)
            }
        }
        XCTAssertGreaterThan(Set(days).count, 3, "The drags crossed only \(Set(days).count) day sections")
        let summary = "distance \(distance)\ndeltas \(deltas.map { Int($0) })\ndays \(days)"
        let attachment = XCTAttachment(string: summary)
        attachment.name = "activity-scroll-steps"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// The same drags under the hitch metric; the ratio is in the result bundle (`tapspend-results-ui-tabs`).
    @MainActor
    func testTheHitchRatioOfDraggingTheLongHistory() {
        let (app, list) = openLongHistory()
        let options = XCTMeasureOptions()
        options.iterationCount = 2
        measure(metrics: [XCTHitchMetric(application: app)], options: options) {
            for _ in 0..<10 { drag(list) }
        }
    }
}
