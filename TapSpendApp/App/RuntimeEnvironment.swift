import Foundation

/// Facts about the process the app is running in.
enum RuntimeEnvironment {
    /// Set to "1" by the `TapSpend` scheme's test action (see `project.yml`), which is the process
    /// environment of the unit-test host. The UI-tested app is launched by the UI test runner with
    /// its own environment, so it never sees this variable.
    static let unitTestHostKey = "TAPSPEND_UNIT_TEST_HOST"

    /// True when the app process only exists to host the unit-test bundle. The unit tests run
    /// inside the real app in the same simulator, so in that process the app must not open the
    /// live store, read or write the real preferences, or install the notification delegate:
    /// tests build their own isolated session and preferences instead.
    static var isHostedByUnitTests: Bool {
        ProcessInfo.processInfo.environment[unitTestHostKey] == "1"
    }
}
