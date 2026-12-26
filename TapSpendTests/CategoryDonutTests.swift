import CoreGraphics
import Testing
@testable import TapSpend

/// Requirement 33.12: where a tap lands on the category donut, as a value from 12 o'clock clockwise.
@Suite("Category donut")
struct CategoryDonutTests {
    private let size = CGSize(width: 300, height: 200)
    private func value(_ x: Double, _ y: Double) -> Double? {
        CategoryDonutView.donutValue(at: CGPoint(x: x, y: y), in: size, total: 100)
    }

    @Test func theRingIsMeasuredClockwiseFromTwelveOClock() {
        #expect(value(150, 10) == 0)
        #expect(value(240, 100) == 25)
        #expect(value(150, 190) == 50)
        #expect(value(60, 100) == 75)
    }

    @Test func theHoleTheCornersAndAnEmptyDonutSelectNothing() {
        #expect(value(150, 100) == nil)
        #expect(value(10, 10) == nil)
        #expect(CategoryDonutView.donutValue(at: CGPoint(x: 150, y: 10), in: size, total: 0) == nil)
    }
}
