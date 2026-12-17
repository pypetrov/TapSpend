import ExpenseCore
import SwiftUI

/// Step 5. A bounded stand-in: task 10.1 replaces the body with the optional App Lock choice.
/// Until then the step only reports that App Lock is off and finishes onboarding.
struct AppLockStepView: View {
    let onFinish: () -> Void

    var body: some View {
        OnboardingStepScaffold(
            step: .appLock,
            symbol: "faceid",
            title: "onboarding.appLock.title",
            message: "onboarding.appLock.message",
            primaryTitle: "onboarding.finish",
            onPrimary: onFinish
        )
    }
}
