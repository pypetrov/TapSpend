import Foundation
import PropertyBased
import Testing
@testable import ExpenseCore

/// Requirements 1.1, 1.6, 1.7 and 1.8: the ordered, resumable onboarding steps.
@Suite("Onboarding progress")
struct OnboardingProgressTests {
    @Test func stepsAreInTheApprovedOrder() {
        #expect(OnboardingStep.allCases == [.privacy, .quickCategories, .notifications, .automationGuide, .appLock])
        #expect(OnboardingStep.allCases.map(\.number) == [1, 2, 3, 4, 5])
    }

    @Test func aFreshUserStartsAtThePrivacySummary() {
        #expect(OnboardingProgress.notStarted.currentStep == .privacy)
        #expect(!OnboardingProgress.notStarted.isComplete)
    }

    @Test func completingTheCurrentStepMovesToTheNext() {
        let progress = OnboardingProgress.notStarted.completing(.privacy)
        #expect(progress.currentStep == .quickCategories)
        #expect(progress.isCompleted(.privacy))
        #expect(!progress.isCompleted(.quickCategories))
    }

    @Test func completingAStepThatIsNotCurrentChangesNothing() {
        let atNotifications = OnboardingProgress(completedCount: 2)
        #expect(atNotifications.completing(.appLock) == atNotifications, "cannot skip ahead")
        #expect(atNotifications.completing(.privacy) == atNotifications, "cannot repeat or go back")
        #expect(atNotifications.completing(.notifications).currentStep == .automationGuide)
    }

    @Test func eachSavedCountResumesAtTheFirstIncompleteStep() {
        for (count, step) in OnboardingStep.allCases.enumerated() {
            #expect(OnboardingProgress(completedCount: count).currentStep == step)
        }
    }

    @Test func finishingTheLastStepCompletesOnboarding() {
        let progress = OnboardingProgress(completedCount: 4).completing(.appLock)
        #expect(progress.isComplete)
        #expect(progress.currentStep == nil)
        #expect(progress.completing(.appLock) == progress, "stays complete")
    }

    @Test func outOfRangeStoredCountsAreClamped() {
        #expect(OnboardingProgress(completedCount: -3) == .notStarted)
        #expect(OnboardingProgress(completedCount: 99).isComplete)
        #expect(OnboardingProgress(completedCount: 99).completedCount == OnboardingStep.count)
    }
}

/// Feature: apple-pay-expense-tracker, onboarding state machine.
/// **Validates: Requirements 1.1, 1.7, 1.8**
@Suite("Onboarding progress properties")
struct OnboardingProgressPropertyTests {
    static let attempts = Gen.int(in: 0...(OnboardingStep.count - 1)).array(of: 0...30)

    @Test func progressOnlyEverAdvancesOneStepAtATimeAndInOrder() async {
        await propertyCheck(count: 500, input: Gen.int(in: -3...8), Self.attempts) { start, attempts in
            var progress = OnboardingProgress(completedCount: start)
            var accepted: [OnboardingStep] = []
            for raw in attempts {
                let step = OnboardingStep(rawValue: raw)!
                let before = progress
                progress = progress.completing(step)
                if progress != before { accepted.append(step) }
                #expect(progress.completedCount - before.completedCount == (step == before.currentStep ? 1 : 0))
                // A saved count always resumes at the first step that is not done.
                #expect(OnboardingProgress(completedCount: progress.completedCount) == progress)
                #expect(progress.isComplete == (progress.completedCount == OnboardingStep.count))
            }
            let first = OnboardingProgress(completedCount: start).completedCount
            #expect(accepted == Array(OnboardingStep.allCases.dropFirst(first).prefix(accepted.count)))
        }
    }

    @Test func completingEveryStepInOrderAlwaysFinishes() async {
        await propertyCheck(count: 100, input: Gen.int(in: 0...OnboardingStep.count)) { start in
            var progress = OnboardingProgress(completedCount: start)
            while let step = progress.currentStep { progress = progress.completing(step) }
            #expect(progress.isComplete)
        }
    }
}
