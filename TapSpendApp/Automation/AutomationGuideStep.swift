import SwiftUI
/// The instructions for the Wallet Transaction automation, in the order the user performs them
/// (requirements 5.1 and 22.3). They are the eight steps confirmed on a real iPhone running iOS 26:
/// the Wallet automation, Create New Shortcut, the TapSpend action, the four connections, and
/// Show/Open When Run off. The raw values are the stable ids of the UI tests.
enum AutomationGuideStep: String, CaseIterable, Identifiable {
    case automation
    case newShortcut
    case action
    case amount
    case merchant
    case cardName
    case walletLabel
    case finish
    var id: String { rawValue }
    /// Localization keys follow the step id, so a step's words are found by its name.
    var titleKey: String { "automation.step.\(rawValue).title" }
    var detailKey: String { "automation.step.\(rawValue).detail" }
    var title: LocalizedStringKey { LocalizedStringKey(titleKey) }
    var detail: LocalizedStringKey { LocalizedStringKey(detailKey) }
    /// Position starting at 1.
    var number: Int { Self.allCases.firstIndex(of: self).map { $0 + 1 } ?? 0 }
}
