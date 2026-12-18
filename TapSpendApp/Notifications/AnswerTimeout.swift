import os
/// Runs `operation` and returns its result, or `fallback` when it has not answered within `timeout`.
///
/// For system calls that are not guaranteed to answer (the notification center does not on a
/// simulator without its daemon). Waiting on one would hold up whatever the user asked for, and the
/// badge updater's queue behind it. The operation is not cancelled, because a system call cannot be;
/// its late answer is dropped.
func answer<Value: Sendable>(
    within timeout: Duration,
    fallback: Value,
    _ operation: @escaping @Sendable () async -> Value
) async -> Value {
    let hasAnswered = OSAllocatedUnfairLock(initialState: false)
    return await withCheckedContinuation { continuation in
        // Only the first of the two tasks below may resume the continuation.
        @Sendable func resume(with value: Value) {
            let isFirst = hasAnswered.withLock { answered in
                defer { answered = true }
                return !answered
            }
            if isFirst { continuation.resume(returning: value) }
        }
        Task { resume(with: await operation()) }
        Task {
            try? await Task.sleep(for: timeout)
            resume(with: fallback)
        }
    }
}
