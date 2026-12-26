import Foundation
import Observation

/// Waits for a stretch of time. A protocol so tests control when the Undo window ends instead of waiting.
protocol UndoClock: Sendable {
    /// Returns after `duration`, or throws `CancellationError` when the calling task is cancelled.
    func sleep(for duration: Duration) async throws
}

/// The real clock.
struct SystemUndoClock: UndoClock {
    func sleep(for duration: Duration) async throws { try await Task.sleep(for: duration) }
}

/// Offers one Undo action at a time for a fixed window, for the whole app (requirement 10.13).
///
/// The offer outlives the screen that made it: the picker is closed by the time Undo is on offer, so
/// the app's shell shows `UndoBanner` for whatever is on offer here. A new offer replaces the old
/// one, which can then no longer be undone. The window starts when the offer is presented and ends
/// after exactly `window`; an Undo that has not been invoked by then is gone.
@MainActor
@Observable
final class UndoCenter {
    /// How long an Undo stays available (requirement 10.13).
    static var window: Duration { UITestLaunch.undoWindow ?? .seconds(5) }

    /// What is on offer. `message` tells the user what Undo would reverse.
    struct Offer: Identifiable {
        let id = UUID()
        let message: String
        fileprivate let action: @MainActor () async -> Bool
    }

    private(set) var offer: Offer?

    @ObservationIgnored private let clock: any UndoClock
    @ObservationIgnored private var expiry: Task<Void, Never>?
    @ObservationIgnored private var isUndoing = false

    init(clock: any UndoClock = SystemUndoClock()) {
        self.clock = clock
    }

    /// Offers Undo for `window`. `undo` returns whether it reversed the change; when it did not, the
    /// offer stays so the user can try again until the window ends.
    func present(message: String, undo: @escaping @MainActor () async -> Bool) {
        expiry?.cancel()
        let offer = Offer(message: message, action: undo)
        self.offer = offer
        let id = offer.id
        expiry = Task { [clock] in
            do { try await clock.sleep(for: Self.window) } catch { return }
            dismiss(id)
        }
    }

    /// Runs the offered Undo. Does nothing when nothing is on offer or an Undo is already running.
    func undo() async {
        guard let offer, !isUndoing else { return }
        isUndoing = true
        defer { isUndoing = false }
        if await offer.action() { dismiss(offer.id) }
    }

    /// Ends `id`'s offer, unless a newer offer has replaced it.
    private func dismiss(_ id: UUID) {
        guard offer?.id == id else { return }
        offer = nil
        expiry?.cancel()
        expiry = nil
    }
}
