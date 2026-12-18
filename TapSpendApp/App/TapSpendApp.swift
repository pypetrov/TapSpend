import SwiftUI

@main
struct TapSpendApp: App {
    /// Nil only when the process hosts the unit tests, which must not touch the real store.
    @State private var session: AppSession?

    init() {
        guard !RuntimeEnvironment.isHostedByUnitTests else {
            _session = State(initialValue: nil)
            return
        }
        UITestLaunch.prepare()
        _session = State(initialValue: AppSession.shared)
        // Before the first scene, so a tap that launched the app is delivered to the router.
        NotificationDelegate.installLive()
    }

    var body: some Scene {
        WindowGroup {
            if let session {
                RootView(session: session)
            }
        }
    }
}
