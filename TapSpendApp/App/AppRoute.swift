import Foundation

/// Every place the app can send the user to from outside the normal navigation flow
/// (a Shortcuts run, a tapped notification, a toolbar button).
enum AppRoute: Hashable, Sendable {
    /// The Home screen.
    case overview
    /// Manual expense entry (requirement 12).
    case addExpense
    /// Edit or delete a stored expense in the manual expense form (requirements 12.5 and 12.6).
    case editExpense(UUID)
    case settings
    /// The one-tap category picker for a captured payment (requirement 9).
    case categoryPicker(UUID)

    /// How the destination is shown on top of the Overview.
    enum Presentation: Equatable, Sendable {
        /// The root screen itself; nothing is presented over it.
        case root
        case sheet
        case fullScreen
    }

    var presentation: Presentation {
        switch self {
        case .overview: return .root
        case .addExpense, .editExpense, .settings: return .sheet
        case .categoryPicker: return .fullScreen
        }
    }
}
