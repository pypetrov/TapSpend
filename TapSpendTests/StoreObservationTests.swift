import ExpenseCore
import Foundation
import Testing
@testable import TapSpend

/// The load-then-follow loop every live list uses (requirement 12.7), with the interleavings pinned
/// down by hand instead of left to timing.
@MainActor
@Suite("Store observation")
struct StoreObservationTests {
    @MainActor
    private final class Counter { var value = 0 }

    /// Records what the loop does, and lets a test act at the exact moment a load runs.
    @MainActor
    private final class Probe {
        var events: [String] = []
        var loadsStarted = 0
        var loadsFinished = 0
        var continuation: AsyncStream<Void>.Continuation?
        var duringLoad: (Int) async -> Void = { _ in }

        func subscribe() -> AsyncStream<Void> {
            events.append("subscribe")
            let (stream, continuation) = AsyncStream<Void>.makeStream()
            self.continuation = continuation
            return stream
        }

        func reload() async {
            loadsStarted += 1
            events.append("load")
            await duringLoad(loadsStarted)
            loadsFinished += 1
        }

        func run() -> Task<Void, Never> {
            Task { await observeStoreChanges(subscribe: { self.subscribe() }, reload: { await self.reload() }) }
        }
    }

    /// A save that lands while the first load is running must produce a second load. A loop that
    /// subscribed after loading would never hear about it, and the list would stay stale.
    @Test(.timeLimit(.minutes(1)))
    func aSaveDuringTheFirstLoadIsNotMissed() async {
        let probe = Probe()
        probe.duringLoad = { number in if number == 1 { probe.continuation?.yield() } }
        let task = probe.run()
        #expect(await eventually { probe.loadsFinished == 2 })
        #expect(probe.events == ["subscribe", "load", "load"])
        task.cancel()
        await task.value
    }

    /// Cancelling while a reload is running waits for that reload and starts no further one, so the
    /// caller may tear the store down as soon as the loop has returned.
    @Test(.timeLimit(.minutes(1)))
    func cancellingWaitsForTheRunningReloadAndStartsNoMore() async {
        let probe = Probe()
        var release: CheckedContinuation<Void, Never>?
        probe.duringLoad = { number in
            guard number == 2 else { return }
            await withCheckedContinuation { release = $0 }
        }
        let task = probe.run()
        #expect(await eventually { probe.loadsFinished == 1 })
        probe.continuation?.yield()
        #expect(await eventually { release != nil })
        task.cancel()
        probe.continuation?.yield()
        release?.resume()
        await task.value
        #expect(probe.loadsStarted == 2 && probe.loadsFinished == 2)
    }

    /// A burst of saves leaves one pending event, not one per save, so a busy screen does not queue
    /// a reload for every save it slept through.
    @Test(.timeLimit(.minutes(1)))
    func aBurstOfSavesIsCoalescedIntoOneEvent() async throws {
        let fixture = try await CategoryFixture.make()
        defer { fixture.destroy() }
        let changes = fixture.repository.changes()
        for name in ["One", "Two", "Three", "Four", "Five"] {
            try await fixture.repository.addCategory(name: name, symbolName: "tag", colorToken: "blue")
        }
        let received = Counter()
        let counting = Task { @MainActor in
            for await _ in changes { received.value += 1 }
        }
        #expect(await eventually { received.value >= 1 })
        try? await Task.sleep(for: .milliseconds(200))
        counting.cancel()
        await counting.value
        #expect(received.value == 1)
    }
}
