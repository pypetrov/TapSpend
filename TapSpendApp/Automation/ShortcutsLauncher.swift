import Foundation
import UIKit

/// Opens the Shortcuts app (requirement 5.2). The function that opens a URL is injected so tests
/// can check the URL and the failure path without leaving the app.
struct ShortcutsLauncher: Sendable {
    /// The documented URL scheme that launches Shortcuts.
    static let url = URL(string: "shortcuts://")!

    let openURL: @MainActor @Sendable (URL) async -> Bool

    /// True if the system accepted the request.
    @MainActor
    func openShortcuts() async -> Bool {
        await openURL(Self.url)
    }

    static let system = ShortcutsLauncher { url in
        await UIApplication.shared.open(url)
    }
}
