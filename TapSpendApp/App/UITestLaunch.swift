import ExpenseCore
import SwiftUI

/// Launch arguments that only the UI tests use. They exist in Debug builds only, so a Release
/// build, and any normal launch, ignores them.
enum UITestLaunch {
    /// Pass `-tapspend.uiTest.resetStore YES` to start from a first-install state: the saved
    /// preferences and the expense store are deleted before the app opens anything. Other launch
    /// arguments (such as the onboarding step) are not saved preferences and still apply.
    static let resetStoreKey = "tapspend.uiTest.resetStore"

    /// Pass `-tapspend.uiTest.colorScheme dark` (or `light`) to force the app's appearance. The
    /// screenshot tour uses it because the simulator's own appearance setting is not reliable in CI.
    static let colorSchemeKey = "tapspend.uiTest.colorScheme"
    /// Pass `-tapspend.uiTest.customRange reversed` to open the Overview's custom-range sheet with the
    /// start day after the end day, so a UI test can check the refusal without picking days in the
    /// system calendar, whose day buttons do not take synthesized taps on iOS 26.
    static let customRangeKey = "tapspend.uiTest.customRange"
    /// Pass `-tapspend.uiTest.signingProfile <hours>` (or `expired`) to give the app a provisioning profile that
    /// expires that many hours from launch. A Simulator build has no profile, so without it no expiry view shows.
    static let signingProfileKey = "tapspend.uiTest.signingProfile"
    /// Pass `-tapspend.uiTest.notificationPermission granted` (or `denied`) to answer the notification permission
    /// request without the system alert. The alert lives in SpringBoard, outside the app's accessibility tree,
    /// and stays on screen into the next launch, covering whatever the next test taps.
    static let notificationPermissionKey = "tapspend.uiTest.notificationPermission"
    /// Pass `-tapspend.uiTest.lastCapture empty` to start with an automated capture that carried no payment
    /// details, so Home shows the empty-capture warning. The standard launch arguments force a first-install
    /// state (`-tapspend.lastAutomatedCapture ""`), which this one replaces; see `TapSpendUITestCase.launchApp`.
    static let lastCaptureKey = "tapspend.uiTest.lastCapture"
    /// Pass `-tapspend.uiTest.undoSeconds <n>` to keep Undo on offer for n seconds. On a slow CI runner one UI
    /// test step can take longer than the real 5-second window, and the Undo button vanished before it was tapped.
    static let undoSecondsKey = "tapspend.uiTest.undoSeconds"
    /// Pass `-tapspend.uiTest.typeSpecimen YES` to show every Text_Role on one screen instead of the app, for the
    /// screenshot review of requirement 37.
    static let typeSpecimenKey = "tapspend.uiTest.typeSpecimen"
    /// Pass `-tapspend.uiTest.backupFixture <valid|invalid|newer>` to show a "Restore test file" row in the Backup
    /// section that reads a built-in file, because the system file picker cannot be driven reliably (task 23.6).
    static let backupFixtureKey = "tapspend.uiTest.backupFixture"
    /// The fixture the UI test chose. Always nil outside Debug builds.
    static var backupFixture: String? {
        #if DEBUG
        UserDefaults.standard.string(forKey: backupFixtureKey)
        #else
        nil
        #endif
    }
    /// Whether to show the type specimen. Always false outside Debug builds.
    static var showsTypeSpecimen: Bool {
        #if DEBUG
        UserDefaults.standard.bool(forKey: typeSpecimenKey)
        #else
        false
        #endif
    }
    // `-tapspend.uiTest.pickerFixture <scenario>` stores a pending payment after launch and opens its
    // category picker; the scenarios are in `PickerFixture`, which reads the argument.

    /// The forced appearance, or nil to follow the system. Always nil outside Debug builds.
    static var colorScheme: ColorScheme? {
        #if DEBUG
        switch UserDefaults.standard.string(forKey: colorSchemeKey) {
        case "dark": .dark
        case "light": .light
        default: nil
        }
        #else
        nil
        #endif
    }

    /// The answer the UI test chose for the permission request, or nil to show the system alert. Always nil outside Debug builds.
    static var notificationPermission: Bool? {
        #if DEBUG
        switch UserDefaults.standard.string(forKey: notificationPermissionKey) {
        case "granted": true
        case "denied": false
        default: nil
        }
        #else
        nil
        #endif
    }
    /// The profile the UI test asked for, or nil to read the build's own. Always nil outside Debug builds.
    static var signingProfile: (any ProvisioningProfileReading)? {
        #if DEBUG
        UserDefaults.standard.string(forKey: signingProfileKey).flatMap { SyntheticProvisioningProfile(argument: $0) }
        #else
        nil
        #endif
    }
    /// The Undo window the UI test asked for, or nil for the real one. Always nil outside Debug builds.
    static var undoWindow: Duration? {
        #if DEBUG
        UserDefaults.standard.object(forKey: undoSecondsKey) != nil
            ? .seconds(UserDefaults.standard.integer(forKey: undoSecondsKey)) : nil
        #else
        nil
        #endif
    }
    /// The dates a new custom range starts with. Always today outside Debug builds.
    static var newCustomRangeDates: OverviewFilterModel.NewRangeDates {
        #if DEBUG
        UserDefaults.standard.string(forKey: customRangeKey) == "reversed" ? .reversed : .today
        #else
        .today
        #endif
    }
    /// Call once at launch, before the store or the preferences are read.
    static func prepare() {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: resetStoreKey) { resetSavedState() }
        if UserDefaults.standard.string(forKey: lastCaptureKey) == "empty" {
            AppPreferences.live.recordAutomatedCapture(at: Date(), completeness: .empty)
        }
        #endif
    }

    #if DEBUG
    private static func resetSavedState() {
        if let domain = Bundle.main.bundleIdentifier {
            UserDefaults.standard.removePersistentDomain(forName: domain)
        }
        // The store file and its -wal and -shm companions all live in this directory.
        if let url = try? PersistenceController.defaultStoreURL() {
            try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
        }
    }
    #endif
}
