import SwiftUI

/// Chooses between the loading state, the blocking retry screen and the real app.
struct RootView: View {
    let session: AppSession
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            switch session.bootstrapper.state {
            case .loading:
                ProgressView()
                    .accessibilityIdentifier("root.loading")
            case .failed(let message):
                StoreRetryView(message: message) {
                    Task { await session.retry() }
                }
            case .ready:
                #if DEBUG
                if UITestLaunch.showsTypeSpecimen {
                    TypeSpecimenView()
                } else if let dependencies = session.bootstrapper.dependencies {
                    AppEntryView(session: session, dependencies: dependencies)
                }
                #else
                if let dependencies = session.bootstrapper.dependencies {
                    AppEntryView(session: session, dependencies: dependencies)
                }
                #endif
            }
        }
        .preferredColorScheme(UITestLaunch.colorScheme)
        .task { await session.start() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task { await session.sceneBecameActive() }
            }
        }
    }
}

/// Shown instead of the app when the expense store cannot be opened. It never offers to delete
/// anything: the stored expenses stay untouched until the store opens again.
struct StoreRetryView: View {
    let message: String
    let onRetry: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label("Can't open your expenses", systemImage: "exclamationmark.triangle")
        } description: {
            Text("TapSpend couldn't open its data. Your expenses have not been changed. Try again, or restart your iPhone if this keeps happening.")
            Text(message)
                .font(.footnote)
                .foregroundStyle(.secondary)
        } actions: {
            Button("Retry", action: onRetry)
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("root.retry")
        }
        .accessibilityIdentifier("root.storeFailure")
    }
}
