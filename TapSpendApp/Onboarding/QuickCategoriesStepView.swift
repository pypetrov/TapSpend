import ExpenseCore
import SwiftUI

/// Step 2: choose the categories offered first when a payment needs one (requirements 1.3, 3.1).
/// Each tap is saved at once by the shared quick-set editor, so Continue only moves on.
struct QuickCategoriesStepView: View {
    let model: QuickSetEditorModel
    let onContinue: () -> Void

    var body: some View {
        OnboardingStepScaffold(
            step: .quickCategories,
            symbol: "square.grid.2x2",
            title: "onboarding.quick.title",
            message: "onboarding.quick.message",
            isPrimaryEnabled: model.canContinue,
            contentIsList: true,
            onPrimary: onContinue
        ) {
            QuickSetEditorSections(model: model)
        }
        .task { await model.observe() }
    }
}
