import ExpenseCore
import Foundation
@testable import TapSpend

/// Helpers for tests of onboarding and settings that run on the same installation as the capture path.
extension OnboardingCoordinator {
    /// Completes the first `count` steps one at a time, the way the screens do.
    func complete(firstSteps count: Int) {
        OnboardingStep.allCases.prefix(count).forEach(complete)
    }
}

extension CaptureRig {
    /// The categories the picker offers for a payment: the quick-set rule over the stored sets
    /// (requirements 4.1 to 4.3), read from the store as it is now.
    func pickerCategories(for payment: ExpenseSnapshot) async throws -> [UUID] {
        let state = try await dependencies.quickSets!.quickSets()
        return QuickSetPolicy().categories(for: payment.cardID, in: state)
    }

    /// An editor over the real store for the default set or one card's set.
    func quickSetEditor(for target: QuickSetTarget) async -> QuickSetEditorModel {
        let model = QuickSetEditorModel(store: dependencies.quickSets!, target: target)
        await model.retry()
        return model
    }

    /// The registered cards, in no particular order.
    func cards() async throws -> [CardSnapshot] { try await dependencies.cards!.cards() }
}
