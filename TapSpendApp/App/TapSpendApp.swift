import SwiftUI

@main
struct TapSpendApp: App {
    @State private var session = AppSession.shared

    var body: some Scene {
        WindowGroup {
            RootView(session: session)
        }
    }
}
