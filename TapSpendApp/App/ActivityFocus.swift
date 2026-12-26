import ExpenseCore
import Foundation

/// What a filter of a drill-down does to the shared Filter_State (requirement 34).
enum FilterChoice<Value: Hashable & Sendable>: Hashable, Sendable {
    /// Leaves the filter as it is.
    case keep
    /// All cards, or all categories.
    case all
    case only(Value)

    /// The filter's value after this choice: nil means all.
    func applied(to current: Value?) -> Value? {
        switch self {
        case .keep: current
        case .all: nil
        case .only(let value): value
        }
    }
}

/// The payments behind a figure on Home or Insights, opened on the Activity tab through `AppRoute.activity`
/// (requirements 33.10 and 34). The shell applies the filters to the shared Filter_State, where the Filter_Row shows
/// them (34.9), and the search and Chart_Selection to the Activity list. A drill-down clears the search and the
/// selection it does not set and shows the list from the top (34.8).
struct ActivityFocus: Hashable, Sendable {
    /// Nil keeps the current period.
    var period: ExpensePeriod?
    var card: FilterChoice<UUID> = .keep
    var category: FilterChoice<UUID> = .keep
    /// The merchant search text; nil clears the search.
    var search: String?
    /// The bars to select; nil clears the selection.
    var selection: ChartSelection?
    /// The Uncategorized entry opens the Pending Inbox instead (34.2).
    var opensPendingInbox = false

    /// This month, all cards, and a category or all categories: the Home figures (34.6, 34.7).
    static func homeMonth(category: FilterChoice<UUID> = .all) -> ActivityFocus {
        ActivityFocus(period: .thisMonth, card: .all, category: category)
    }

    /// The same focus with Home's period and card filter, for a category row that Home shares with Insights.
    var onHome: ActivityFocus {
        opensPendingInbox ? self : .homeMonth(category: category == .keep ? .all : category)
    }
}
