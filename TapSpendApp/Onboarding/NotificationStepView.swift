import ExpenseCore
import SwiftUI

/// Step 3: asks for permission to show alerts, play sounds and set badges as soon as it appears
/// (requirement 1.4). If the user refuses, the step explains where payments will wait and lets
/// them continue (requirements 1.5 and 1.6).
struct NotificationStepView: View {
    let model: NotificationStepModel
    let onContinue: () -> Void

    var body: some View {
        OnboardingStepScaffold(
            step: .notifications,
            symbol: model.phase == .denied ? "bell.slash" : "bell.badge",
            title: "onboarding.notifications.title",
            message: model.phase == .denied
                ? "onboarding.notifications.denied.message"
                : "onboarding.notifications.message",
            isPrimaryEnabled: model.phase == .denied,
            onPrimary: onContinue
        )
        .task {
            await model.requestPermission()
            if model.phase == .granted { onContinue() }
        }
    }
}
