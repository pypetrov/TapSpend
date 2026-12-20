import Foundation
/// Emits once for each time `name` is posted to `center`, until the consuming task is cancelled. The
/// Overview uses it for the system's significant-time-change notification (midnight, a new time zone,
/// a clock change), and a test posts its own name to a private center.
func notificationSignals(named name: Notification.Name, in center: NotificationCenter = .default) -> AsyncStream<Void> {
    AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
        let token = ObserverToken(center.addObserver(forName: name, object: nil, queue: nil) { _ in continuation.yield() })
        continuation.onTermination = { _ in center.removeObserver(token.value) }
    }
}
/// Lets a notification-center token cross a concurrency boundary; it is only ever used to unregister.
final class ObserverToken: @unchecked Sendable {
    let value: NSObjectProtocol
    init(_ value: NSObjectProtocol) { self.value = value }
}
