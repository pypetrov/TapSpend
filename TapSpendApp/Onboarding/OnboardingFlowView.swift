import ExpenseCore
import SwiftUI

/// Shows the coordinator's current step. Each step reports completion back to the coordinator,
/// which saves it before the next step appears.
struct OnboardingFlowView: View {
    let coordinator: OnboardingCoordinator
    @State private var quickCategories: QuickSetEditorModel
    @State private var notifications: NotificationStepModel
    @State private var automationGuide: AutomationGuideModel

    init(coordinator: OnboardingCoordinator, dependencies: AppDependencies) {
        self.coordinator = coordinator
        _quickCategories = State(initialValue: QuickSetEditorModel(
            store: dependencies.quickSets ?? UnavailableQuickSetStore(), target: .defaultSet
        ))
        _notifications = State(initialValue: NotificationStepModel(
            requestAuthorization: { await dependencies.requestNotificationPermission() }
        ))
        _automationGuide = State(initialValue: AutomationGuideModel(launcher: dependencies.shortcuts))
    }

    var body: some View {
        Group {
            if let step = coordinator.currentStep {
                content(for: step)
                    .id(step)
                    .transition(.opacity)
            }
        }
        .animation(.default, value: coordinator.currentStep)
    }

    @ViewBuilder
    private func content(for step: OnboardingStep) -> some View {
        switch step {
        case .privacy:
            PrivacyStepView { coordinator.complete(.privacy) }
        case .quickCategories:
            QuickCategoriesStepView(model: quickCategories) { coordinator.complete(.quickCategories) }
        case .notifications:
            NotificationStepView(model: notifications) { coordinator.complete(.notifications) }
        case .automationGuide:
            AutomationGuideStepView(model: automationGuide) { coordinator.complete(.automationGuide) }
        case .appLock:
            AppLockStepView { coordinator.complete(.appLock) }
        }
    }
}
