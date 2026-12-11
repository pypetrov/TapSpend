import SwiftUI

@main
struct TapSpendApp: App {
    @State private var session = AppSession.shared

    init() {
        // Before the first scene, so a tap that launched the app is delivered to the router.
        NotificationDelegate.installLive()
    }

    var body: some Scene {
        WindowGroup {
            RootView(session: session)
        }
    }
}
