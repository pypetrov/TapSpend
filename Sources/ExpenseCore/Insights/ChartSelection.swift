import Foundation

/// Which payments a selected range of chart bars stands for (requirements 33.5, 33.6, 33.7 and 33.15).
///
/// The range indexes the buckets that `InsightsAggregator` produced for the same period, so the selected bars
/// and the listed payments cannot disagree: with the same filters, the members' total in the plotted currency is the
/// sum of the selected bar heights.
public struct ChartSelection: Hashable, Sendable {
    /// The first selected bucket. Never after `lastBucket`.
    public let firstBucket: Int
    /// The last selected bucket, inclusive.
    public let lastBucket: Int

    /// One bar.
    public init(bucket: Int) {
        self.init(from: bucket, to: bucket)
    }

    /// The bars from one touched bar to another. A drag to the left names the later bar first, so the ends are ordered.
    public init(from first: Int, to last: Int) {
        firstBucket = max(min(first, last), 0)
        lastBucket = max(max(first, last), 0)
    }

    public var isSingleBucket: Bool { firstBucket == lastBucket }

    /// The half-open interval from the start of the first selected bucket to the start of the bucket after the
    /// last one, or to the end of the period for its last bucket. Indexes beyond the buckets are clamped to them,
    /// and the result never reaches outside `period`.
    public func interval(in buckets: [ChartBucket], period: DateInterval, granularity: ChartGranularity,
                         calendar: Calendar) -> DateInterval {
        guard !buckets.isEmpty else { return DateInterval(start: period.start, duration: 0) }
        let last = min(lastBucket, buckets.count - 1)
        let first = min(firstBucket, last)
        let start = max(buckets[first].start, period.start)
        let component: Calendar.Component = granularity == .day ? .day : .month
        let naturalEnd = last + 1 < buckets.count
            ? buckets[last + 1].start
            : calendar.dateInterval(of: component, for: buckets[last].start)?.end ?? period.end
        let end = min(max(naturalEnd, start), period.end)
        return DateInterval(start: start, end: max(end, start))
    }

    /// The expenses paid inside the interval, in their original order. Expenses outside the period are never
    /// members, whatever the caller passed.
    public func members(_ expenses: [ExpenseSnapshot], buckets: [ChartBucket], period: DateInterval,
                        granularity: ChartGranularity, calendar: Calendar) -> [ExpenseSnapshot] {
        let range = interval(in: buckets, period: period, granularity: granularity, calendar: calendar)
        return expenses.filter { range.containsHalfOpen($0.paymentDate) }
    }

    /// The members' totals per currency. An expense with no amount adds to no total.
    public func totals(_ members: [ExpenseSnapshot]) -> [CurrencyCode: Decimal] {
        var totals: [CurrencyCode: Decimal] = [:]
        for money in members.compactMap(\.money) { totals[money.currency, default: 0] += money.amount }
        return totals
    }
}
