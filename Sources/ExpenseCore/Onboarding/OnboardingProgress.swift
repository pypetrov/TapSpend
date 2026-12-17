import Foundation

/// The onboarding screens, in the order they are shown (requirement 1.1).
///
/// The raw value is the step's position, so a stored "number of completed steps" always points at
/// the first step that is still to do.
public enum OnboardingStep: Int, CaseIterable, Hashable, Sendable {
    case privacy
    case quickCategories
    case notifications
    case automationGuide
    case appLock

    /// The step's place in the flow, starting at 1 (for "Step 2 of 5").
    public var number: Int { rawValue + 1 }

    public static var count: Int { allCases.count }
}

/// How far the user has got through onboarding. A plain value, so the rules are testable without
/// any screen or storage; the app saves `completedCount` after every change.
///
/// Steps are completed strictly in order. Completing any step other than the current one changes
/// nothing, so a repeated tap or a stale callback can never skip ahead or move backwards.
public struct OnboardingProgress: Equatable, Sendable {
    /// How many steps are done, from 0 (not started) to `OnboardingStep.count` (finished).
    public let completedCount: Int

    /// Values outside the valid range (for example from a newer or damaged preference) are clamped.
    public init(completedCount: Int) {
        self.completedCount = min(max(completedCount, 0), OnboardingStep.count)
    }

    public static let notStarted = OnboardingProgress(completedCount: 0)

    /// The first step that is not done, or nil once onboarding is finished (requirement 1.8).
    public var currentStep: OnboardingStep? { OnboardingStep(rawValue: completedCount) }

    /// True once every step is done; the app then opens the Home screen (requirement 1.7).
    public var isComplete: Bool { currentStep == nil }

    public func isCompleted(_ step: OnboardingStep) -> Bool { step.rawValue < completedCount }

    /// The progress after `step` is done. Only the current step can be completed.
    public func completing(_ step: OnboardingStep) -> OnboardingProgress {
        step.rawValue >= completedCount ? OnboardingProgress(completedCount: completedCount + 1) : self
    }
}
