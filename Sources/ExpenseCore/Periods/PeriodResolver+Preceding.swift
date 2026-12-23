import Foundation

extension PeriodResolver {
    /// The period before the selected one, ending exactly where it starts (requirement 27.16): Yesterday
    /// for Today, Last week for This week, and so on. A custom range gets the range of the same number of
    /// local days that ends at its start.
    public func preceding(_ period: ExpensePeriod, now: Date, calendar: Calendar) throws -> DateInterval {
        let current = try interval(for: period, now: now, calendar: calendar)
        func unit(_ component: Calendar.Component) throws -> DateInterval {
            guard let before = calendar.dateInterval(of: component, for: current.start.addingTimeInterval(-1)) else {
                throw PeriodError.unresolvable
            }
            return before
        }
        switch period {
        case .today, .yesterday: return try unit(.day)
        case .thisWeek, .lastWeek: return try unit(.weekOfYear)
        case .thisMonth, .lastMonth: return try unit(.month)
        case .thisYear: return try unit(.year)
        case .custom:
            let days = InsightsExtras().startedDays(of: current, now: current.end, calendar: calendar)
            guard let shifted = calendar.date(byAdding: .day, value: -days, to: current.start) else {
                throw PeriodError.unresolvable
            }
            let start = calendar.startOfDay(for: shifted)
            guard start < current.start else { throw PeriodError.unresolvable }
            return DateInterval(start: start, end: current.start)
        }
    }
}
