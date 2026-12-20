import ExpenseCore
import Foundation
extension InsightsPresenter {
    func chart(for insights: CurrencyInsights, granularity: ChartGranularity) -> InsightsChart {
        let points = insights.chart.map { bucket in
            InsightsChart.Point(
                start: bucket.start,
                plotValue: Self.plotValue(bucket.total),
                amountText: formatter.string(for: Money(amount: bucket.total, currency: insights.currency)),
                label: bucketLabel(bucket.start, granularity: granularity)
            )
        }
        let title = granularity == .day ? String(localized: "insights.chart.title.day") : String(localized: "insights.chart.title.month")
        let peak = Self.peak(of: insights.chart).map { bucket in
            String(
                localized: "insights.chart.peak \(formatter.string(for: Money(amount: bucket.total, currency: insights.currency))) \(bucketLabel(bucket.start, granularity: granularity))"
            )
        }
        return InsightsChart(
            currency: insights.currency, granularity: granularity, titleText: title, points: points, peakText: peak,
            accessibilityLabel: Self.spoken([title, insights.currency.rawValue] + (peak.map { [$0] } ?? []))
        )
    }
    /// The only place an exact amount becomes a `Double`: the plot needs a number to place a bar. The
    /// precision lost here moves a bar by far less than a pixel and never reaches any text.
    static func plotValue(_ amount: Decimal) -> Double {
        NSDecimalNumber(decimal: amount).doubleValue
    }
    /// The bucket with the highest total, the earliest one on a tie. Nil when every bucket is empty.
    static func peak(of buckets: [ChartBucket]) -> ChartBucket? {
        buckets.reduce(nil as ChartBucket?) { best, bucket in
            guard bucket.total > 0 else { return best }
            guard let best else { return bucket }
            return bucket.total > best.total ? bucket : best
        }
    }
    /// "4 May" for a day, "May 2026" for a month, in the filter's calendar and time zone.
    func bucketLabel(_ start: Date, granularity: ChartGranularity) -> String {
        let style = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
        switch granularity {
        case .day: return start.formatted(style.day().month(.wide))
        case .month: return start.formatted(style.month(.wide).year())
        }
    }
}
