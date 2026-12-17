import ExpenseCore
import SwiftUI

/// Step 1: what TapSpend does and does not do with the user's data (requirements 1.2, 16.1, 16.2).
struct PrivacyStepView: View {
    let onContinue: () -> Void

    var body: some View {
        OnboardingStepScaffold(
            step: .privacy,
            symbol: "lock.shield",
            title: "onboarding.privacy.title",
            message: "onboarding.privacy.message",
            onPrimary: onContinue
        ) {
            VStack(alignment: .leading, spacing: 20) {
                OnboardingFactRow(
                    symbol: "person.crop.circle.badge.xmark",
                    title: "onboarding.privacy.noAccount.title",
                    detail: "onboarding.privacy.noAccount.detail"
                )
                OnboardingFactRow(
                    symbol: "iphone",
                    title: "onboarding.privacy.onDevice.title",
                    detail: "onboarding.privacy.onDevice.detail"
                )
                OnboardingFactRow(
                    symbol: "eye.slash",
                    title: "onboarding.privacy.noTracking.title",
                    detail: "onboarding.privacy.noTracking.detail"
                )
            }
        }
    }
}
