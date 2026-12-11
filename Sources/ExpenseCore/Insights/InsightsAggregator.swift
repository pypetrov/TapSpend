import Foundation

/// Pure, exact aggregation behind the Overview screen (requirement 14).
public struct InsightsAggregator: Sendable {
    /// Periods of at most this many days get daily chart buckets; longer ones get monthly buckets.
    public static let maximumDailyChartDays = 31

    public init() {}

    public func aggregate(expenses: [ExpenseSnapshot], query: InsightsQuery, calendar: Calendar) -> InsightsSnapshot {
        let matching = expenses.filter { expense in
            query.interval.containsHalfOpen(expense.paymentDate)
                && (query.cardID == nil || expense.cardID == query.cardID)
                && (query.categoryID == nil || expense.categoryID == query.categoryID)
        }

        let granularity = Self.granularity(for: query.interval, calendar: calendar)
        return InsightsSnapshot(
            granularity: granularity,
            currencies: currencyInsights(from: matching, interval: query.interval, granularity: granularity, calendar: calendar),
            dayGroups: dayGroups(from: matching, calendar: calendar)
        )
    }

    // MARK: - Granularity

    /// Daily buckets when the period touches at most 31 local days, otherwise monthly.
    ///
    /// Days are counted by stepping through the calendar's own day boundaries, which stays
    /// correct on days that are 23 or 25 hours long and on days that start at 01:00 because a clock
    /// change skipped midnight. The loop stops as soon as the answer is known.
    static func granularity(for interval: DateInterval, calendar: Calendar) -> ChartGranularity {
        var days = 0
        var cursor = calendar.startOfDay(for: interval.start)
        while cursor < interval.end {
            days += 1
            if days > maximumDailyChartDays { return .month }
            guard let next = calendar.dateInterval(of: .day, for: cursor)?.end, next > cursor else { return .month }
            cursor = next
        }
        return .day
    }

    // MARK: - Per currency

    private func currencyInsights(
        from matching: [ExpenseSnapshot],
        interval: DateInterval,
        granularity: ChartGranularity,
        calendar: Calendar
    ) -> [CurrencyInsights] {
        // Expenses without an amount contribute to nothing here (requirement 14.6).
        let priced = matching.compactMap { expense in expense.money.map { (expense: expense, money: $0) } }
        let byCurrency = Dictionary(grouping: priced) { $0.money.currency }

        return byCurrency.keys.sorted().map { currency in
            let entries = byCurrency[currency] ?? []
            let total = entries.reduce(Decimal(0)) { $0 + $1.money.amount }

            // Categories
            var categoryTotals: [CategoryRowKey: (total: Decimal, count: Int)] = [:]
            for entry in entries {
                let key: CategoryRowKey = entry.expense.categoryID.map(CategoryRowKey.category) ?? .uncategorized
                let current = categoryTotals[key] ?? (0, 0)
                categoryTotals[key] = (current.total + entry.money.amount, current.count + 1)
            }
            let categoryRows = categoryTotals
                .map { CategoryRow(key: $0.key, total: $0.value.total,
                                   share: total == 0 ? 0 : $0.value.total / total, count: $0.value.count) }
                .sorted { Self.ordered($0.total, Self.sortName($0.key), $1.total, Self.sortName($1.key)) }

            // Cards
            var cardTotals: [CardRowKey: (total: Decimal, count: Int)] = [:]
            for entry in entries {
                let key: CardRowKey = entry.expense.cardID.map(CardRowKey.card) ?? .unknown
                let current = cardTotals[key] ?? (0, 0)
                cardTotals[key] = (current.total + entry.money.amount, current.count + 1)
            }
            let cardRows = cardTotals
                .map { CardRow(key: $0.key, total: $0.value.total, count: $0.value.count) }
                .sorted { Self.ordered($0.total, Self.sortName($0.key), $1.total, Self.sortName($1.key)) }

            return CurrencyInsights(
                currency: currency, total: total, count: entries.count,
                categoryRows: categoryRows, cardRows: cardRows,
                chart: chart(for: entries.map { ($0.expense.paymentDate, $0.money.amount) },
                             interval: interval, granularity: granularity, calendar: calendar)
            )
        }
    }

    /// Descending by total; equal totals fall back to a stable name so the order never depends on input order.
    private static func ordered(_ totalA: Decimal, _ nameA: String, _ totalB: Decimal, _ nameB: String) -> Bool {
        totalA != totalB ? totalA > totalB : nameA < nameB
    }

    private static func sortName(_ key: CategoryRowKey) -> String {
        switch key {
        case .category(let id): return "0" + id.uuidString
        case .uncategorized: return "1"          // after every named category
        }
    }

    private static func sortName(_ key: CardRowKey) -> String {
        switch key {
        case .card(let id): return "0" + id.uuidString
        case .unknown: return "1"
        }
    }

    // MARK: - Chart

    private func chart(
        for payments: [(date: Date, amount: Decimal)],
        interval: DateInterval,
        granularity: ChartGranularity,
        calendar: Calendar
    ) -> [ChartBucket] {
        func bucketStart(_ date: Date) -> Date {
            switch granularity {
            case .day: return calendar.startOfDay(for: date)
            case .month: return calendar.dateInterval(of: .month, for: date)?.start ?? calendar.startOfDay(for: date)
            }
        }
        func next(after start: Date) -> Date? {
            let component: Calendar.Component = granularity == .day ? .day : .month
            guard let end = calendar.dateInterval(of: component, for: start)?.end, end > start else { return nil }
            return end
        }

        var totals: [Date: Decimal] = [:]
        for payment in payments { totals[bucketStart(payment.date), default: 0] += payment.amount }

        // One bucket for every day or month of the period, including empty ones.
        var buckets: [ChartBucket] = []
        var cursor: Date? = bucketStart(interval.start)
        while let start = cursor, start < interval.end {
            buckets.append(ChartBucket(start: start, total: totals[start] ?? 0))
            cursor = next(after: start)
        }
        return buckets
    }

    // MARK: - Day groups

    private func dayGroups(from matching: [ExpenseSnapshot], calendar: Calendar) -> [DayGroup] {
        let byDay = Dictionary(grouping: matching) { calendar.startOfDay(for: $0.paymentDate) }
        return byDay.keys.sorted(by: >).map { day in
            let expenses = (byDay[day] ?? []).sorted {
                $0.paymentDate != $1.paymentDate ? $0.paymentDate > $1.paymentDate : $0.id.uuidString > $1.id.uuidString
            }
            return DayGroup(dayStart: day, expenses: expenses)
        }
    }
}
