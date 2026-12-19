import ExpenseCore
import SwiftUI

/// The entries of the period menu: every period `PeriodResolver` knows plus the custom range
/// (requirement 13.1). `ExpensePeriod.custom` carries dates, so the menu needs this dateless form.
enum PeriodChoice: CaseIterable, Identifiable, Hashable {
    case today, yesterday, thisWeek, lastWeek, thisMonth, lastMonth, thisYear, custom

    var id: Self { self }

    /// The choice that shows `period` as selected.
    init(_ period: ExpensePeriod) {
        switch period {
        case .today: self = .today
        case .yesterday: self = .yesterday
        case .thisWeek: self = .thisWeek
        case .lastWeek: self = .lastWeek
        case .thisMonth: self = .thisMonth
        case .lastMonth: self = .lastMonth
        case .thisYear: self = .thisYear
        case .custom: self = .custom
        }
    }

    /// The period this choice selects at once. Nil for the custom range, which needs dates first.
    var period: ExpensePeriod? {
        switch self {
        case .today: .today
        case .yesterday: .yesterday
        case .thisWeek: .thisWeek
        case .lastWeek: .lastWeek
        case .thisMonth: .thisMonth
        case .lastMonth: .lastMonth
        case .thisYear: .thisYear
        case .custom: nil
        }
    }

    /// The localization key, which is also the end of the menu item's accessibility identifier.
    var key: String {
        switch self {
        case .today: "overview.period.today"
        case .yesterday: "overview.period.yesterday"
        case .thisWeek: "overview.period.thisWeek"
        case .lastWeek: "overview.period.lastWeek"
        case .thisMonth: "overview.period.thisMonth"
        case .lastMonth: "overview.period.lastMonth"
        case .thisYear: "overview.period.thisYear"
        case .custom: "overview.period.custom"
        }
    }

    var title: LocalizedStringKey { LocalizedStringKey(key) }
}
