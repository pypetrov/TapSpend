import Foundation

/// The date ranges the Insights screen can show (requirement 13.1).
public enum ExpensePeriod: Hashable, Sendable {
    case today
    case yesterday
    case thisWeek
    case lastWeek
    case thisMonth
    case lastMonth
    case thisYear
    /// A range chosen by the user. `start` and `end` are any instants on the first and last
    /// selected day; both days are included.
    case custom(start: Date, end: Date)

    /// A Current_Period always contains the current time: Today, This week, This month or This year. Spending pace
    /// is shown only for these (requirement 32). A custom range is never one, even when it includes today.
    public var isCurrent: Bool {
        switch self {
        case .today, .thisWeek, .thisMonth, .thisYear: true
        case .yesterday, .lastWeek, .lastMonth, .custom: false
        }
    }
}

public enum PeriodError: Error, Equatable, Sendable {
    /// The selected start day is after the selected end day (requirement 13.9).
    case reversedCustomRange
    /// The calendar could not produce an interval for the requested unit.
    case unresolvable
}

/// Turns a period into a concrete range of time.
///
/// Every result is a half-open interval: it includes `start` and excludes `end`. Boundaries
/// come from the supplied calendar and time zone, never from fixed 24-hour arithmetic, so a day
/// can be 23 or 25 hours long around a daylight-saving change, and weeks begin on the
/// calendar's first weekday (requirements 13.2 to 13.8).
public struct PeriodResolver: Sendable {
    public init() {}

    public func interval(for period: ExpensePeriod, now: Date, calendar: Calendar) throws -> DateInterval {
        func unit(_ component: Calendar.Component, containing date: Date) throws -> DateInterval {
            guard let interval = calendar.dateInterval(of: component, for: date) else { throw PeriodError.unresolvable }
            return interval
        }
        /// The unit that ends exactly where `current` starts.
        func previous(_ component: Calendar.Component, before current: DateInterval) throws -> DateInterval {
            try unit(component, containing: current.start.addingTimeInterval(-1))
        }

        switch period {
        case .today:
            return try unit(.day, containing: now)
        case .yesterday:
            return try previous(.day, before: unit(.day, containing: now))
        case .thisWeek:
            return try unit(.weekOfYear, containing: now)
        case .lastWeek:
            return try previous(.weekOfYear, before: unit(.weekOfYear, containing: now))
        case .thisMonth:
            return try unit(.month, containing: now)
        case .lastMonth:
            return try previous(.month, before: unit(.month, containing: now))
        case .thisYear:
            return try unit(.year, containing: now)
        case .custom(let start, let end):
            let firstDay = calendar.startOfDay(for: start)
            let lastDay = calendar.startOfDay(for: end)
            guard firstDay <= lastDay else { throw PeriodError.reversedCustomRange }
            let dayAfterEnd = try unit(.day, containing: lastDay).end
            return DateInterval(start: firstDay, end: dayAfterEnd)
        }
    }
}

extension DateInterval {
    /// Half-open containment: includes `start`, excludes `end`. (`DateInterval.contains` includes both.)
    public func containsHalfOpen(_ date: Date) -> Bool { date >= start && date < end }
}
