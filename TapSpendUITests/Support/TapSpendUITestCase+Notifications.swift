import XCTest
extension TapSpendUITestCase {
    /// Makes the app answer the onboarding notification step's permission request itself, with a refusal, so the
    /// system alert never appears. The alert belongs to SpringBoard and stays up after `terminate()`, so an alert
    /// raised by one launch covered Home in the next (CI run 50789290002), and the step with a refusal keeps its
    /// own screen and its Continue button, which is what the tour captures. `launchApp` adds it to every launch.
    static let deniedNotificationPermission = ["-tapspend.uiTest.notificationPermission", "denied"]
}
