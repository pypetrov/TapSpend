import ExpenseCore
import Foundation
import Observation

/// The Overview's filters: the period, one card or all, one category or all (requirements 13.1,
/// 13.9, 14.1 and 14.13). It owns the `InsightsQuery` the Overview's totals, charts and list read,
/// and keeps the card and category options current with the store.
///
/// The calendar carries the time zone and first weekday, and `now` is the clock, so every period
/// resolves the same way in tests as on a device (requirements 13.2 to 13.8).
@MainActor
@Observable
final class OverviewFilterModel {
    /// Why the last attempt to change the period was refused. The period itself is unchanged.
    enum PeriodIssue: Equatable {
        /// The custom start day is after the end day (requirement 13.9).
        case reversedDates
        /// The calendar could not produce the period.
        case unavailable
    }

    /// The dates the sheet starts with for a new custom range: both today, or (for the UI tests, which
    /// cannot pick a day in the system calendar reliably) a reversed range from today back to yesterday.
    enum NewRangeDates {
        case today
        case reversed
    }

    /// The selected period, as the last one that resolved.
    private(set) var period: ExpensePeriod = .thisMonth
    /// What the Overview shows: the period's interval and the selected card and category.
    private(set) var query: InsightsQuery
    private(set) var periodIssue: PeriodIssue?

    /// Whether the custom-range sheet is open. The sheet edits `draftStart` and `draftEnd`, which only
    /// become the period when `applyCustomRange()` accepts them.
    private(set) var isEditingCustomRange = false
    var draftStart: Date
    var draftEnd: Date

    /// Cards by display name.
    private(set) var cards: [CardSnapshot] = []
    /// Categories that can still be assigned, by name.
    private(set) var activeCategories: [CategorySnapshot] = []
    /// Archived categories stay selectable, because past expenses keep them (requirement 2.6).
    private(set) var archivedCategories: [CategorySnapshot] = []

    var periodChoice: PeriodChoice { PeriodChoice(period) }
    /// Today, This week, This month or This year: the periods that show spending pace (requirement 32).
    var isCurrentPeriod: Bool { period.isCurrent }
    var cardID: UUID? { query.cardID }
    var categoryID: UUID? { query.categoryID }
    var selectedCard: CardSnapshot? { cardID.flatMap { id in cards.first { $0.id == id } } }
    var selectedCategory: CategorySnapshot? {
        categoryID.flatMap { id in (activeCategories + archivedCategories).first { $0.id == id } }
    }

    /// The first and last day of the selected custom range, for its label. Nil for the named periods.
    var customRangeDays: (start: Date, end: Date)? {
        if case .custom(let start, let end) = period { (start, end) } else { nil }
    }

    /// The selected custom range written for the filter bar, such as "5 – 9 Mar 2026". Nil for the named periods.
    var customRangeLabel: String? {
        guard let days = customRangeDays else { return nil }
        let style = Date.IntervalFormatStyle(
            date: .abbreviated, time: .omitted,
            locale: calendar.locale ?? .autoupdatingCurrent, calendar: calendar, timeZone: calendar.timeZone
        )
        return style.format(days.start..<days.end)
    }

    @ObservationIgnored private let store: any FilterOptionsStoring
    /// The calendar every period resolves with. The insights use the same one, so days and months agree.
    @ObservationIgnored let calendar: Calendar
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let newRangeDates: NewRangeDates
    @ObservationIgnored private let resolver = PeriodResolver()

    /// Starts on This month, all cards and all categories (requirement 14.13).
    init(
        store: any FilterOptionsStoring, calendar: Calendar = .autoupdatingCurrent,
        now: @escaping () -> Date = { Date() }, newRangeDates: NewRangeDates = .today
    ) {
        self.store = store
        self.calendar = calendar
        self.now = now
        self.newRangeDates = newRangeDates
        let start = now()
        // The calendar always has a month for a date; the empty interval only stands in if it ever does not.
        query = (try? InsightsQuery.launchDefault(now: start, calendar: calendar))
            ?? InsightsQuery(interval: DateInterval(start: start, duration: 0))
        draftStart = start
        draftEnd = start
    }

    /// The period before the selected one (requirement 27.16), or nil when the calendar cannot produce it.
    var precedingInterval: DateInterval? {
        try? resolver.preceding(period, now: now(), calendar: calendar)
    }

    // MARK: - Period
    /// Selects a named period at once. The custom range opens its sheet instead, because it needs dates.
    func select(_ choice: PeriodChoice) {
        if let period = choice.period {
            apply(period)
        } else {
            beginCustomRange()
        }
    }

    /// Opens the custom-range sheet, starting from the current custom range or from `newRangeDates`.
    func beginCustomRange() {
        if let days = customRangeDays {
            (draftStart, draftEnd) = days
        } else {
            draftStart = now()
            switch newRangeDates {
            case .today: draftEnd = draftStart
            case .reversed: draftEnd = calendar.date(byAdding: .day, value: -1, to: draftStart) ?? draftStart
            }
        }
        periodIssue = nil
        isEditingCustomRange = true
    }

    /// Uses the dates in the sheet. Dates in the wrong order keep the previous period and the sheet
    /// open with a message (requirement 13.9).
    func applyCustomRange() {
        if apply(.custom(start: draftStart, end: draftEnd)) { isEditingCustomRange = false }
    }

    func cancelCustomRange() {
        periodIssue = nil
        isEditingCustomRange = false
    }

    /// Resolves the selected period again against the clock. The interval of This month or Today moves on
    /// when the day or month changes, so whatever shows the query calls this when time has passed.
    func refreshPeriod() {
        apply(period)
    }

    /// Re-resolves the period each time `changes` emits (the day or month rolled over), until the calling
    /// task is cancelled. A custom range resolves to the same days, so it is never replaced.
    func followClock(_ changes: AsyncStream<Void>) async {
        for await _ in changes { refreshPeriod() }
    }
    @discardableResult
    private func apply(_ candidate: ExpensePeriod) -> Bool {
        do {
            query.interval = try resolver.interval(for: candidate, now: now(), calendar: calendar)
            period = candidate
            periodIssue = nil
            return true
        } catch PeriodError.reversedCustomRange {
            periodIssue = .reversedDates
        } catch {
            periodIssue = .unavailable
        }
        return false
    }

    // MARK: - Card and category

    /// Nil selects all cards.
    func selectCard(_ id: UUID?) { query.cardID = id }

    /// Nil selects all categories.
    func selectCategory(_ id: UUID?) { query.categoryID = id }
    /// Applies a drill-down's period, card and category (requirement 34); what it keeps stays as it is.
    func apply(_ focus: ActivityFocus) {
        if let period = focus.period { apply(period) }
        query.cardID = focus.card.applied(to: query.cardID)
        query.categoryID = focus.category.applied(to: query.categoryID)
    }

    // MARK: - Options

    /// Loads the cards and categories, then keeps them current until the calling task is cancelled.
    func observe() async {
        await observeStoreChanges(subscribe: { store.changes() }, reload: { await reload() })
    }

    private func reload() async {
        // A failed refresh keeps what is already shown.
        if let latest = try? await store.cards() {
            cards = latest.sorted { $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending }
            // A card that is gone matches nothing, so the filter goes back to all cards.
            if let selected = cardID, !latest.contains(where: { $0.id == selected }) { query.cardID = nil }
        }
        if let latest = try? await store.categories() {
            let sorted = latest.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            activeCategories = sorted.filter(\.isActive)
            archivedCategories = sorted.filter(\.isArchived)
            // A deleted custom category matches nothing, so the filter goes back to all categories (requirement 25.16).
            if let selected = categoryID, !latest.contains(where: { $0.id == selected }) { query.categoryID = nil }
        }
    }
}
