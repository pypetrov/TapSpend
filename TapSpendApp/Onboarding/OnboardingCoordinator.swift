import ExpenseCore
import Foundation
import Observation

/// Holds how far the user is through onboarding and saves every completed step at once, so the
/// next launch resumes at the first step that is not done (requirements 1.7 and 1.8).
///
/// The ordering rules live in `OnboardingProgress`; this class only connects them to storage.
@MainActor
@Observable
final class OnboardingCoordinator {
    private(set) var progress: OnboardingProgress
    @ObservationIgnored private let preferences: AppPreferences

    init(preferences: AppPreferences) {
        self.preferences = preferences
        progress = OnboardingProgress(completedCount: preferences.completedOnboardingSteps)
    }

    /// The step to show now, or nil once onboarding is finished.
    var currentStep: OnboardingStep? { progress.currentStep }

    var isComplete: Bool { progress.isComplete }

    /// Marks the step done and saves it. Does nothing for a step that is not the current one.
    func complete(_ step: OnboardingStep) {
        let next = progress.completing(step)
        guard next != progress else { return }
        preferences.completedOnboardingSteps = max(0, next.completedCount - 1)
        progress = next
    }
}
