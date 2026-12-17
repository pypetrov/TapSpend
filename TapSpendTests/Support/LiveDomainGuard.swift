import Foundation
@testable import TapSpend

/// Detects tests that write into the app's real preferences, which the unit-test host shares with
/// the installed app and the UI tests in the same simulator.
enum LiveDomainGuard {
    /// Keys the app owns in its real preferences domain right now.
    static func tapSpendKeys() -> Set<String> {
        let domain = Bundle.main.bundleIdentifier.flatMap { UserDefaults.standard.persistentDomain(forName: $0) } ?? [:]
        return Set(domain.keys.filter { $0.hasPrefix("tapspend.") })
    }

    /// Keys present before the tests used the app's code; earlier runs of the app may have left some.
    /// Read once, by the first test helper that is used, which is before any code under test runs.
    static let baseline = tapSpendKeys()
}
