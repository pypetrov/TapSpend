import Foundation

/// The four top-level tabs, in the order of the tab bar (requirement 27.1).
enum AppTab: String, CaseIterable, Hashable, Sendable {
    case home, activity, insights, settings
}

/// Every place the app can send the user to from outside the normal navigation flow
/// (a Shortcuts run, a tapped notification, a toolbar button).
enum AppRoute: Hashable, Sendable {
    /// The Home tab. A route that cannot be shown (for example a payment that no longer exists) ends here.
    case overview
    /// Another tab.
    case tab(AppTab)
    /// Manual expense entry (requirement 12).
    case addExpense
    /// Edit or delete a stored expense in the manual expense form (requirements 12.5 and 12.6).
    case editExpense(UUID)
    /// The one-tap category picker for a captured payment (requirement 9).
    case categoryPicker(UUID)
    /// The Activity tab narrowed to the payments behind a figure (requirement 34).
    case activity(ActivityFocus)

    /// How the destination is shown on top of the Overview.
    enum Presentation: Equatable, Sendable {
        /// A tab of the tab bar; nothing is presented over it.
        case root
        case sheet
        case fullScreen
    }

    var presentation: Presentation {
        switch self {
        case .overview, .tab, .activity: return .root
        case .addExpense, .editExpense: return .sheet
        case .categoryPicker: return .fullScreen
        }
    }
}
