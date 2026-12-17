import ExpenseCore
import SwiftUI

/// Step 4. A bounded stand-in: task 7.2 replaces the body with the reusable Automation Guide
/// (also shown from Settings). The step slot, its completion and its identifier stay the same.
struct AutomationGuideStepView: View {
    let onContinue: () -> Void

    var body: some View {
        OnboardingStepScaffold(
            step: .automationGuide,
            symbol: "wand.and.stars",
            title: "onboarding.automation.title",
            message: "onboarding.automation.message",
            onPrimary: onContinue
        )
    }
}
