import ExpenseCore
import SwiftUI

/// Step 4: the Automation Guide inside the onboarding layout. The same guide is available later
/// from Settings, so this step can be finished without setting anything up yet.
struct AutomationGuideStepView: View {
    let model: AutomationGuideModel
    let onContinue: () -> Void

    var body: some View {
        OnboardingStepScaffold(
            step: .automationGuide,
            symbol: "wand.and.stars",
            title: "onboarding.automation.title",
            message: "onboarding.automation.message",
            onPrimary: onContinue
        ) {
            AutomationGuideView(model: model)
        }
    }
}
