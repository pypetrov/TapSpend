import Foundation

/// The load-then-follow loop behind every list that stays current with the store.
///
/// It subscribes before the first load, so a save that lands while that load is running is not
/// missed, then reloads once per change until the calling task is cancelled. A reload that is
/// already running is awaited, never abandoned, and no new one starts after cancellation, so the
/// caller can wait for this function to return and know the store is no longer being read.
@MainActor
func observeStoreChanges(
    subscribe: () -> AsyncStream<Void>,
    reload: () async -> Void
) async {
    let changes = subscribe()
    guard !Task.isCancelled else { return }
    await reload()
    for await _ in changes {
        guard !Task.isCancelled else { return }
        await reload()
    }
}
