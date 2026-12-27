import Foundation

/// How fast one currency is being spent in a Current_Period (requirement 32). Exact values; only the `displayed`
/// ones are rounded, to the currency's fraction digits.
public struct SpendingPace: Hashable, Sendable {
    public let currency: CurrencyCode
    public let spent: Decimal
    /// `spent × periodDays ÷ elapsedDays`, unrounded.
    public let projected: Decimal
    public let previousTotal: Decimal
    /// The local days from the period's start through the day containing now, 1...periodDays.
    public let elapsedDays: Int
    public let periodDays: Int
    /// `max(limit − spent, 0) ÷ remaining days including today`, unrounded. Nil without a limit.
    public let remainingPerDay: Decimal?

    /// The projection as shown: rounded half away from zero (32.7).
    public var displayedProjection: Decimal {
        projected.rounded(toFractionDigits: CurrencyMetadata.fractionDigits(for: currency), .plain)
    }
    /// The daily allowance as shown: rounded down, so the allowances never add up to more than what is left.
    public var displayedRemainingPerDay: Decimal? {
        remainingPerDay?.rounded(toFractionDigits: CurrencyMetadata.fractionDigits(for: currency), .down)
    }
    /// The projection minus the previous period's total (32.4), from the exact projection.
    public var projectedDifference: Decimal { projected - previousTotal }
    /// The local days left, today included.
    public var remainingDays: Int { periodDays - elapsedDays + 1 }
}

/// One local day of a cumulative series: day 1 is the period's first local day.
public struct CumulativePoint: Hashable, Sendable {
    public let dayIndex: Int
    public let runningTotal: Decimal

    public init(dayIndex: Int, runningTotal: Decimal) {
        self.dayIndex = dayIndex
        self.runningTotal = runningTotal
    }
}

/// The running totals of the selected period and the one before it, for the cumulative chart (32.10 to 32.12).
public struct CumulativePace: Hashable, Sendable {
    /// Day 1 through the current day.
    public let current: [CumulativePoint]
    /// Day 1 through the preceding period's last day.
    public let previous: [CumulativePoint]
    /// The current running total through today minus the preceding one through the same day of its period, or
    /// through its last day when it is shorter.
    public let samePointDifference: Decimal
}

/// The pure arithmetic behind the Spending_Pace_Section (requirement 32). Days are local calendar days found by
/// walking the injected calendar's day boundaries, so a 23- or 25-hour daylight-saving day counts as one day (32.8).
public struct SpendingPaceCalculator: Sendable {
    public init() {}

    public func pace(currency: CurrencyCode, spent: Decimal, previousTotal: Decimal, interval: DateInterval,
                     now: Date, calendar: Calendar, limit: Decimal?) -> SpendingPace {
        let periodDays = Self.dayStarts(of: interval, calendar: calendar).count
        let elapsed = min(InsightsExtras().startedDays(of: interval, now: now, calendar: calendar), max(periodDays, 1))
        // Multiplying first keeps the division's error to the last digit of Decimal's precision (32.7).
        let projected = spent * Decimal(max(periodDays, 1)) / Decimal(elapsed)
        let remaining = max(periodDays, 1) - elapsed + 1
        let perDay = limit.map { max($0 - spent, 0) / Decimal(remaining) }
        return SpendingPace(
            currency: currency, spent: spent, projected: projected, previousTotal: previousTotal,
            elapsedDays: elapsed, periodDays: max(periodDays, 1), remainingPerDay: perDay)
    }

    /// The running totals of `currency` per local day. `expenses` are those matching the card and category filters;
    /// this keeps those paid in each interval. The current series runs through the day containing `now`.
    public func cumulative(expenses: [ExpenseSnapshot], currency: CurrencyCode, interval: DateInterval,
                           preceding: DateInterval, now: Date, calendar: Calendar) -> CumulativePace {
        let elapsed = InsightsExtras().startedDays(of: interval, now: now, calendar: calendar)
        let current = Array(Self.series(expenses, currency: currency, interval: interval, calendar: calendar).prefix(elapsed))
        let previous = Self.series(expenses, currency: currency, interval: preceding, calendar: calendar)
        let today = current.last?.runningTotal ?? 0
        let sameDay = previous.isEmpty ? 0 : previous[min(current.count, previous.count) - 1].runningTotal
        return CumulativePace(current: current, previous: previous, samePointDifference: today - sameDay)
    }

    // MARK: - Days

    /// The start of every local day that begins inside `interval`, oldest first.
    public static func dayStarts(of interval: DateInterval, calendar: Calendar) -> [Date] {
        var starts: [Date] = []
        var cursor = calendar.startOfDay(for: interval.start)
        while cursor < interval.end {
            starts.append(cursor)
            guard let next = calendar.dateInterval(of: .day, for: cursor)?.end, next > cursor else { break }
            cursor = next
        }
        return starts
    }

    /// The running total after each local day of `interval`, for the expenses of `currency` paid inside it.
    private static func series(_ expenses: [ExpenseSnapshot], currency: CurrencyCode, interval: DateInterval,
                               calendar: Calendar) -> [CumulativePoint] {
        let starts = dayStarts(of: interval, calendar: calendar)
        let index = Dictionary(uniqueKeysWithValues: starts.enumerated().map { ($1, $0) })
        var daily = [Decimal](repeating: 0, count: starts.count)
        for expense in expenses where interval.containsHalfOpen(expense.paymentDate) {
            guard let money = expense.money, money.currency == currency,
                  let day = index[calendar.startOfDay(for: expense.paymentDate)] else { continue }
            daily[day] += money.amount
        }
        var running: Decimal = 0
        return daily.enumerated().map { offset, amount in
            running += amount
            return CumulativePoint(dayIndex: offset + 1, runningTotal: running)
        }
    }
}
