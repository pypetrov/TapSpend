import Foundation
import Observation

/// Asks for notification permission when the step is reached (requirement 1.4). A refusal is a
/// normal outcome: the step explains it and the user continues (requirements 1.5 and 1.6).
@MainActor
@Observable
final class NotificationStepModel {
    enum Phase: Equatable {
        case notAsked
        case asking
        case granted
        case denied
    }

    private(set) var phase: Phase = .notAsked
    @ObservationIgnored private let requestAuthorization: @Sendable () async -> Bool

    init(requestAuthorization: @escaping @Sendable () async -> Bool) {
        self.requestAuthorization = requestAuthorization
    }

    /// Shows the system prompt once. Later calls do nothing, so the screen can call it on every appearance.
    func requestPermission() async {
        guard phase == .notAsked else { return }
        phase = .asking
        phase = await requestAuthorization() ? .granted : .denied
    }
}
