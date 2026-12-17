import SwiftUI

/// Decides what a launch shows once the store is open: onboarding until every step is done, then
/// the Home shell on every later launch (requirements 1.7 and 1.8).
struct AppEntryView: View {
    let session: AppSession
    let dependencies: AppDependencies
    @State private var onboarding: OnboardingCoordinator

    init(session: AppSession, dependencies: AppDependencies) {
        self.session = session
        self.dependencies = dependencies
        _onboarding = State(initialValue: OnboardingCoordinator(preferences: dependencies.preferences))
    }

    var body: some View {
        if onboarding.isComplete {
            ShellView(session: session, dependencies: dependencies)
        } else {
            OnboardingFlowView(coordinator: onboarding, dependencies: dependencies)
        }
    }
}
