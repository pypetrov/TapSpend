import ExpenseCore
import Foundation

extension InsightsPresenter {
    /// One currency's pace section (requirement 32) as text and plot values. `dayStarts` are the local days of the
    /// selected period, in order, which name the days and place the axis labels.
    func pace(_ pace: SpendingPace, series: CumulativePace, dayStarts: [Date]) -> InsightsPaceText {
        let currency = pace.currency
        func money(_ amount: Decimal) -> String { formatter.string(for: Money(amount: amount, currency: currency)) }
        let spent = String(localized: "insights.pace.spent \(money(pace.spent))")
        let projection = String(localized: "insights.pace.projection \(money(pace.displayedProjection))")
        let previous = String(localized: "insights.previous \(money(pace.previousTotal))")
        // From the shown projection, so the three figures on screen add up.
        let change = pace.displayedProjection - pace.previousTotal
        let projectionChange: String = switch ChangeDirection(difference: change, currency: currency) {
        case .more: String(localized: "insights.pace.projectedUp \(money(change))")
        case .less: String(localized: "insights.pace.projectedDown \(money(-change))")
        case .same: String(localized: "insights.pace.projectedSame")
        }
        let samePointDifference = series.samePointDifference
        let samePoint: String = switch ChangeDirection(difference: samePointDifference, currency: currency) {
        case .more: String(localized: "insights.pace.samePointUp \(money(samePointDifference))")
        case .less: String(localized: "insights.pace.samePointDown \(money(-samePointDifference))")
        case .same: String(localized: "insights.pace.samePointSame")
        }
        return InsightsPaceText(
            spentText: spent, projectionText: projection, previousText: previous,
            projectionChangeText: projectionChange, samePointText: samePoint,
            accessibilityLabel: Self.spoken([String(localized: "insights.pace.title"), spent, projection, previous,
                                             projectionChange, samePoint]),
            chart: paceChart(pace, series: series, dayStarts: dayStarts, money: money))
    }

    private func paceChart(_ pace: SpendingPace, series: CumulativePace, dayStarts: [Date],
                           money: (Decimal) -> String) -> PaceChart {
        func points(_ series: [CumulativePoint]) -> [PaceChart.Point] {
            series.map { PaceChart.Point(dayIndex: $0.dayIndex, plotValue: Self.plotValue($0.runningTotal)) }
        }
        let today = series.current.last ?? CumulativePoint(dayIndex: 1, runningTotal: 0)
        let projection = [
            PaceChart.Point(dayIndex: today.dayIndex, plotValue: Self.plotValue(today.runningTotal)),
            PaceChart.Point(dayIndex: pace.periodDays, plotValue: Self.plotValue(pace.displayedProjection)),
        ]
        // Every day up to 31 days; for a year, each month's first day with the month's name (33.1, 32.14).
        let labelsMonths = dayStarts.count > InsightsAggregator.maximumDailyChartDays
        let style = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
        let axisLabels: [PaceChart.AxisLabel] = dayStarts.enumerated().compactMap { offset, start in
            if !labelsMonths { return PaceChart.AxisLabel(dayIndex: offset + 1, text: start.formatted(style.day())) }
            guard calendar.component(.day, from: start) == 1 else { return nil }
            return PaceChart.AxisLabel(dayIndex: offset + 1, text: start.formatted(style.month(.abbreviated)))
        }
        let dayLabels = dayStarts.map { bucketLabel($0, granularity: .day) }
        let readouts = dayLabels.enumerated().map { offset, label in
            let day = offset + 1
            // The preceding period may be shorter: its last day stands for the days it does not have (32.12).
            let before = series.previous.isEmpty ? Decimal(0) : series.previous[min(day, series.previous.count) - 1].runningTotal
            if day <= series.current.count {
                return String(localized: "insights.pace.readout \(label) \(money(series.current[day - 1].runningTotal)) \(money(before))")
            }
            return String(localized: "insights.pace.readout.previous \(label) \(money(before))")
        }
        return PaceChart(
            current: points(series.current), previous: points(series.previous), projection: projection,
            periodDays: pace.periodDays, todayIndex: today.dayIndex, axisLabels: axisLabels, labelsMonths: labelsMonths,
            readouts: readouts, dayLabels: dayLabels)
    }
}
