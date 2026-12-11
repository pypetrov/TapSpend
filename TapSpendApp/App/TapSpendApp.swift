import SwiftUI

@main
struct TapSpendApp: App {
    var body: some Scene {
        WindowGroup {
            PlaceholderRootView()
        }
    }
}

/// Temporary root screen. Replaced by the real shell in task 6.1.
struct PlaceholderRootView: View {
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "creditcard")
                .font(.system(size: 44))
                .accessibilityHidden(true)
            Text("TapSpend")
                .font(.largeTitle.bold())
        }
        .padding()
    }
}
