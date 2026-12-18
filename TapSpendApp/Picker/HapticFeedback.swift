import UIKit
/// The confirming tap the picker gives when a payment is filed. A protocol so tests can record it.
@MainActor
protocol HapticFeedback {
    func success()
}
/// The device's success haptic.
struct SystemHaptics: HapticFeedback {
    func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
}
