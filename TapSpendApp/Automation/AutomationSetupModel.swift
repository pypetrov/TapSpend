import ExpenseCore
import Foundation
import Observation
/// The automation state Home reacts to, kept current with the preferences: a capture recorded while Home
/// is open (through the App Intent) changes `state`, and so the banner, with no relaunch (requirements
/// 23.3 and 23.5). The preferences stay the only store of the state; this model only re-reads them when
/// `AppPreferences.automationSetupDidChange` says they were written.
@MainActor
@Observable
final class AutomationSetupModel {
    private(set) var state: AutomationSetupState
    /// The banner to show, if any. Home shows this one banner and nothing else about the automation.
    var banner: AutomationSetupState.HomeBanner? { state.homeBanner }
    /// Whether the Automation Guide sheet is open. Both banners open it (requirements 5.4 and 23.4).
    var isGuidePresented = false
    @ObservationIgnored private let preferences: AppPreferences
    init(preferences: AppPreferences) {
        self.preferences = preferences
        state = preferences.automationSetup
    }
    func openGuide() { isGuidePresented = true }
    /// Re-reads the preferences, then again after every capture, until the calling task is cancelled.
    /// It subscribes before the first read, so a capture between the two is not missed.
    func observe() async {
        let captures = notificationSignals(named: AppPreferences.automationSetupDidChange)
        state = preferences.automationSetup
        for await _ in captures {
            state = preferences.automationSetup
        }
    }
}
