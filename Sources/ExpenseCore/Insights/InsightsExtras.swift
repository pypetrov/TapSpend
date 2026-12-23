import Foundation

/// One currency's total in the selected period against the preceding one (requirements 27.3 and 27.16).
public struct PeriodComparison: Hashable, Sendable {
    public let currency: CurrencyCode
    public let current: Decimal
    public let previous: Decimal
    public var difference: Decimal { current - previous }

    public init(currency: CurrencyCode, current: Decimal, previous: Decimal) {
        self.currency = currency
        self.current = current
        self.previous = previous
    }
}

/// A merchant's total in one currency (requirement 27.14).
public struct MerchantRow: Hashable, Sendable {
    /// `TextNormalizer.walletOrMerchant` of the merchant: what payments are grouped by.
    public let normalized: String
    /// The merchant text of the most recent payment of the group.
    public let label: String
    public let total: Decimal
    public let count: Int
}

/// The Home and Insights figures beyond the totals and breakdowns of `InsightsAggregator`.
/// All amounts are exact decimals and each currency is handled on its own (requirement 14.11).
public struct InsightsExtras: Sendable {
    public init() {}

    /// Per currency that has an amount in either list, ordered by code: the totals of both.
    public func comparisons(current: [ExpenseSnapshot], previous: [ExpenseSnapshot]) -> [PeriodComparison] {
        let now = Self.totals(current)
        let before = Self.totals(previous)
        return Set(now.keys).union(before.keys).sorted().map {
            PeriodComparison(currency: $0, current: now[$0] ?? 0, previous: before[$0] ?? 0)
        }
    }

    /// The first `limit` category rows of each currency; the snapshot already orders them by descending
    /// total with a stable tie-break.
    public func topCategories(_ snapshot: InsightsSnapshot, limit: Int) -> [CurrencyCode: [CategoryRow]] {
        Dictionary(uniqueKeysWithValues: snapshot.currencies.map { ($0.currency, Array($0.categoryRows.prefix(max(0, limit)))) })
    }

    /// Per currency, up to `limit` merchants by descending total, then by normalized name. Only payments
    /// that match the query and have both an amount and a merchant count.
    public func topMerchants(_ expenses: [ExpenseSnapshot], query: InsightsQuery, limit: Int) -> [CurrencyCode: [MerchantRow]] {
        struct Group {
            var total: Decimal = 0
            var count = 0
            var latest: ExpenseSnapshot
        }
        var groups: [CurrencyCode: [String: Group]] = [:]
        for expense in expenses where Self.matches(expense, query) {
            guard let money = expense.money, let merchant = expense.merchant else { continue }
            let key = TextNormalizer.walletOrMerchant(merchant)
            guard !key.isEmpty else { continue }
            var group = groups[money.currency]?[key] ?? Group(latest: expense)
            group.total += money.amount
            group.count += 1
            if Self.isMoreRecent(expense, than: group.latest) { group.latest = expense }
            groups[money.currency, default: [:]][key] = group
        }
        return groups.mapValues { byName in
            let rows = byName.map { name, group in
                MerchantRow(
                    normalized: name,
                    label: TextNormalizer.collapseWhitespace(group.latest.merchant ?? name),
                    total: group.total, count: group.count)
            }
            let ordered = rows.sorted { $0.total != $1.total ? $0.total > $1.total : $0.normalized < $1.normalized }
            return Array(ordered.prefix(max(0, limit)))
        }
    }

    /// `total` divided by the number of local days of `interval` that have started at `now` (at least 1).
    public func averagePerDay(total: Decimal, interval: DateInterval, now: Date, calendar: Calendar) -> Decimal {
        total / Decimal(startedDays(of: interval, now: now, calendar: calendar))
    }

    /// The local days of `interval` whose start is at or before `now`, never fewer than 1.
    public func startedDays(of interval: DateInterval, now: Date, calendar: Calendar) -> Int {
        var days = 0
        var cursor = calendar.startOfDay(for: interval.start)
        while cursor < interval.end, cursor <= now {
            days += 1
            guard let next = calendar.dateInterval(of: .day, for: cursor)?.end, next > cursor else { break }
            cursor = next
        }
        return max(1, days)
    }

    // MARK: - Helpers

    private static func totals(_ expenses: [ExpenseSnapshot]) -> [CurrencyCode: Decimal] {
        var totals: [CurrencyCode: Decimal] = [:]
        for expense in expenses {
            if let money = expense.money { totals[money.currency, default: 0] += money.amount }
        }
        return totals
    }

    private static func matches(_ expense: ExpenseSnapshot, _ query: InsightsQuery) -> Bool {
        query.interval.containsHalfOpen(expense.paymentDate)
            && (query.cardID == nil || expense.cardID == query.cardID)
            && (query.categoryID == nil || expense.categoryID == query.categoryID)
    }

    /// Newest payment date wins; equal dates fall back to the id so the label never depends on input order.
    private static func isMoreRecent(_ a: ExpenseSnapshot, than b: ExpenseSnapshot) -> Bool {
        a.paymentDate != b.paymentDate ? a.paymentDate > b.paymentDate : a.id.uuidString > b.id.uuidString
    }
}
