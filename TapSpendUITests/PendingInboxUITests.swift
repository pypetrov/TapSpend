import XCTest
/// Requirements 11.1 to 11.3 on screen, with four pending payments (`severalPending`): Home's banner
/// opens the Pending Inbox, which lists them oldest first; selecting one opens its picker, and filing
/// it returns to the Inbox with one payment fewer and Home counting one fewer.
final class PendingInboxUITests: TapSpendUITestCase {
    /// Merchants of the fixture's pending payments, oldest first. The newest one opens at launch.
    private let merchants = ["Lidl", "Shell", "Kaufland", "Costa Coffee"]
    @MainActor
    func testBannerOpensTheInboxAndFilingAPaymentShrinksTheListAndTheCount() {
        let app = launchPicker("severalPending")
        guard waitForPickerElement("destination.categoryPicker", in: app) else { return }
        // The fixture opens the newest payment's picker; skipping leaves all four pending.
        let skip = app.buttons["picker.skip"]
        XCTAssertTrue(skip.waitForExistence(timeout: 10), "Skip is not shown")
        skip.tap()
        waitForPickerToClose(in: app)
        let banner = app.buttons["overview.pending"]
        XCTAssertTrue(banner.waitForExistence(timeout: 10), "Home shows no pending banner")
        XCTAssertTrue(banner.label.contains("4"), "The banner reads \(banner.label)")
        banner.tap()
        XCTAssertTrue(element("pending.list", in: app).waitForExistence(timeout: 10), "The Inbox did not open")
        assertRows(merchants, in: app)
        // Selecting the oldest opens its picker, and a tile files it.
        let first = rowIdentifiers(in: app)[0]
        row(first, in: app).tap()
        guard waitForPickerElement("destination.categoryPicker", in: app) else { return }
        XCTAssertEqual(element("picker.merchant", in: app).label, "Lidl")
        let food = app.buttons["picker.tile.food"]
        XCTAssertTrue(food.waitForExistence(timeout: 10), "The Food tile is not shown")
        food.tap()
        waitForPickerToClose(in: app)
        // Back on the Inbox, which lost the filed payment.
        XCTAssertTrue(element("pending.list", in: app).waitForExistence(timeout: 10), "The Inbox is not shown after filing")
        assertRows(Array(merchants.dropFirst()), in: app)
        app.buttons["BackButton"].tap()
        XCTAssertTrue(banner.waitForExistence(timeout: 10))
        XCTAssertTrue(banner.label.contains("3"), "Home still reads \(banner.label)")
    }
    /// The identifiers of the Inbox rows from top to bottom (a row can be exposed as a cell and a button).
    @MainActor
    private func rowIdentifiers(in app: XCUIApplication) -> [String] {
        var seen: [String] = []
        for candidate in app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'pending.row.'")).allElementsBoundByIndex
        where !seen.contains(candidate.identifier) {
            seen.append(candidate.identifier)
        }
        return seen
    }
    @MainActor
    private func row(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }
    /// Waits until the Inbox lists exactly these merchants, in this order.
    @MainActor
    private func assertRows(_ expected: [String], in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let deadline = Date().addingTimeInterval(10)
        var labels: [String] = []
        repeat {
            labels = rowIdentifiers(in: app).map { row($0, in: app).label }
            if labels.count == expected.count { break }
            Thread.sleep(forTimeInterval: 0.3)
        } while Date() < deadline
        XCTAssertEqual(labels.count, expected.count, "The Inbox lists \(labels)", file: file, line: line)
        for (label, merchant) in zip(labels, expected) {
            XCTAssertTrue(label.contains(merchant), "Expected \(merchant) in row \"\(label)\" of \(labels)", file: file, line: line)
        }
    }
}
