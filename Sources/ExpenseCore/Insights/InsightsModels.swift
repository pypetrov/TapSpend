import Foundation

/// What to include: expenses paid inside `interval` (half-open), optionally for one card
/// and/or one category (requirement 14.1).
public struct InsightsQuery: Equatable, Sendable {
    public var interval: DateInterval
    public var cardID: UUID?
    public var categoryID: UUID?

    public init(interval: DateInterval, cardID: UUID? = nil, categoryID: UUID? = nil) {
        self.interval = interval
        self.cardID = cardID
        self.categoryID = categoryID
    }
}

public enum CategoryRowKey: Hashable, Sendable {
    case category(UUID)
    /// Payments with an amount that have not been filed yet (requirement 14.5).
    case uncategorized
}

public enum CardRowKey: Hashable, Sendable {
    case card(UUID)
    /// Payments with no card (requirement 14.7).
    case unknown
}

public struct CategoryRow: Equatable, Sendable {
    public let key: CategoryRowKey
    public let total: Decimal
    /// This row's total as a fraction (0 to 1) of the currency total.
    public let share: Decimal
    public let count: Int
}

public struct CardRow: Equatable, Sendable {
    public let key: CardRowKey
    public let total: Decimal
    public let count: Int
}

public struct ChartBucket: Equatable, Sendable {
    /// Start of the day (or month) this bucket covers.
    public let start: Date
    public let total: Decimal
}

public enum ChartGranularity: Equatable, Sendable {
    case day
    case month
}

/// Everything shown for one currency. Currencies are never mixed or converted (requirement 14.11).
public struct CurrencyInsights: Equatable, Sendable {
    public let currency: CurrencyCode
    public let total: Decimal
    public let count: Int
    /// Ordered by descending total.
    public let categoryRows: [CategoryRow]
    /// Ordered by descending total.
    public let cardRows: [CardRow]
    /// One bucket for every day (or month) of the period, including empty ones.
    public let chart: [ChartBucket]
}

public struct DayGroup: Equatable, Sendable {
    public let dayStart: Date
    /// Newest first.
    public let expenses: [ExpenseSnapshot]
}

public struct InsightsSnapshot: Equatable, Sendable {
    public let granularity: ChartGranularity
    /// Only currencies that have at least one matching expense with an amount, ordered by code.
    public let currencies: [CurrencyInsights]
    /// All matching expenses (including those without an amount), grouped by day, newest day first.
    public let dayGroups: [DayGroup]

    public var matchingExpenseCount: Int { dayGroups.reduce(0) { $0 + $1.expenses.count } }
    /// True when nothing matches, so the UI shows its empty state (requirement 14.12).
    public var isEmpty: Bool { dayGroups.isEmpty }
}

extension InsightsQuery {
    /// What the Overview shows when the app launches: this month, all cards, all categories (requirement 14.13).
    public static func launchDefault(now: Date, calendar: Calendar) throws -> InsightsQuery {
        InsightsQuery(interval: try PeriodResolver().interval(for: .thisMonth, now: now, calendar: calendar))
    }
}
