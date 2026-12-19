import Foundation
import Testing
@testable import TapSpend

/// Requirement 10.13: Undo is on offer for exactly five seconds, measured on an injected clock.
@MainActor
@Suite("Undo center")
struct UndoCenterTests {
    /// Counts how often Undo ran, and whether it should report success.
    @MainActor
    private final class Action {
        var runs = 0
        var succeeds = true
        func run() async -> Bool {
            runs += 1
            return succeeds
        }
    }
    private func present(_ center: UndoCenter, _ action: Action, _ message: String = "Discarded", clock: ManualUndoClock) async {
        center.present(message: message) { await action.run() }
        // Time only moves once the window waits on the clock. A replaced offer's wait ends at once, so
        // exactly one wait is open.
        #expect(await eventually { clock.sleeperCount == 1 })
    }

    @Test func theOfferStaysForTheWholeWindowAndGoesAtExactlyFiveSeconds() async {
        let clock = ManualUndoClock()
        let center = UndoCenter(clock: clock)
        await present(center, Action(), clock: clock)
        #expect(center.offer?.message == "Discarded")
        clock.advance(by: .seconds(5) - .milliseconds(1))
        try? await Task.sleep(for: .milliseconds(50))
        #expect(center.offer != nil)
        clock.advance(by: .milliseconds(1))
        #expect(await eventually { center.offer == nil })
    }

    @Test func undoInsideTheWindowRunsOnceAndEndsTheOffer() async {
        let clock = ManualUndoClock()
        let center = UndoCenter(clock: clock)
        let action = Action()
        await present(center, action, clock: clock)
        clock.advance(by: .seconds(4))
        await center.undo()
        #expect(action.runs == 1 && center.offer == nil)
        await center.undo()
        #expect(action.runs == 1)
    }

    @Test func undoAfterTheWindowDoesNothing() async {
        let clock = ManualUndoClock()
        let center = UndoCenter(clock: clock)
        let action = Action()
        await present(center, action, clock: clock)
        clock.advance(by: .seconds(5))
        #expect(await eventually { center.offer == nil })
        await center.undo()
        #expect(action.runs == 0)
    }

    @Test func aFailedUndoKeepsTheOfferUntilTheWindowEnds() async {
        let clock = ManualUndoClock()
        let center = UndoCenter(clock: clock)
        let action = Action()
        action.succeeds = false
        await present(center, action, clock: clock)
        await center.undo()
        #expect(action.runs == 1 && center.offer != nil)
        action.succeeds = true
        await center.undo()
        #expect(action.runs == 2 && center.offer == nil)
    }

    @Test func aNewOfferReplacesTheOldOneAndStartsItsOwnWindow() async {
        let clock = ManualUndoClock()
        let center = UndoCenter(clock: clock)
        let first = Action()
        let second = Action()
        await present(center, first, "First", clock: clock)
        clock.advance(by: .seconds(3))
        await present(center, second, "Second", clock: clock)
        // The first window would end now; the second has two seconds left.
        clock.advance(by: .seconds(3))
        try? await Task.sleep(for: .milliseconds(50))
        #expect(center.offer?.message == "Second")
        await center.undo()
        #expect(first.runs == 0 && second.runs == 1)
    }
}
