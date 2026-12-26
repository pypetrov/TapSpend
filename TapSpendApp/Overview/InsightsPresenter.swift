import ExpenseCore
import Foundation

/// Turns the aggregator's exact results into the text the Overview shows (requirement 14). Amounts
/// are formatted from `Decimal` by `MoneyFormatter`; only the displayed share is rounded.
/// The order of sections and rows is the snapshot's, which is already deterministic.
struct InsightsPresenter {
    let formatter: MoneyFormatter
    let locale: Locale
    /// The calendar the filters resolved the period with, so days and months are named as they were bucketed.
    let calendar: Calendar
    /// Names and styles for the rows. A category or card missing here still gets a row, because its money counts.
    let categories: [UUID: CategorySnapshot]
    let cards: [UUID: CardSnapshot]

    init(
        locale: Locale = .current, calendar: Calendar = .current,
        categories: [UUID: CategorySnapshot] = [:], cards: [UUID: CardSnapshot] = [:]
    ) {
        self.formatter = MoneyFormatter(locale: locale)
        self.locale = locale
        self.calendar = calendar
        self.categories = categories
        self.cards = cards
    }

    func sections(for snapshot: InsightsSnapshot) -> [InsightsSection] {
        snapshot.currencies.map { section(for: $0, granularity: snapshot.granularity) }
    }

    func section(for insights: CurrencyInsights, granularity: ChartGranularity) -> InsightsSection {
        let totalText = formatter.string(for: Money(amount: insights.total, currency: insights.currency))
        let countText = Self.countText(insights.count)
        return InsightsSection(
            currency: insights.currency,
            totalText: totalText,
            countText: countText,
            totalAccessibilityLabel: Self.spoken([String(localized: "insights.total.label"), totalText, countText]),
            categoryRows: insights.categoryRows.map { categoryRow($0, currency: insights.currency) },
            cardRows: insights.cardRows.map { cardRow($0, currency: insights.currency) },
            chart: chart(for: insights, granularity: granularity)
        )
    }

    // MARK: - Rows

    func categoryRow(_ row: CategoryRow, currency: CurrencyCode) -> InsightsRow {
        let id: String
        let title: String
        let icon: InsightsRow.Icon
        let focus: ActivityFocus
        switch row.key {
        case .uncategorized:
            id = "uncategorized"
            title = String(localized: "insights.category.uncategorized")
            icon = .category(symbolName: "tray", colorToken: "gray")
            focus = ActivityFocus(opensPendingInbox: true)
        case .category(let categoryID):
            focus = ActivityFocus(category: .only(categoryID))
            let category = categories[categoryID]
            id = category?.builtInKey ?? categoryID.uuidString
            title = category?.name ?? String(localized: "insights.category.unknown")
            icon = .category(symbolName: category?.symbolName ?? "questionmark", colorToken: category?.colorToken ?? "gray")
        }
        let amountText = formatter.string(for: Money(amount: row.total, currency: currency))
        let countText = Self.countText(row.count)
        return InsightsRow(
            id: id, identifier: "insights.category.\(id)", title: title, icon: icon,
            amountText: amountText, shareText: shareText(row.share), countText: countText,
            accessibilityLabel: Self.spoken([title, amountText, spokenShareText(row.share), countText]),
            plotValue: Self.plotValue(row.total), focus: focus
        )
    }

    func cardRow(_ row: CardRow, currency: CurrencyCode) -> InsightsRow {
        let id: String
        let title: String
        let colorToken: String
        var focus: ActivityFocus?
        switch row.key {
        case .unknown:
            id = "unknown"
            title = String(localized: "insights.card.unknown")
            colorToken = "gray"
        case .card(let cardID):
            focus = ActivityFocus(card: .only(cardID))
            let card = cards[cardID]
            id = cardID.uuidString
            title = card?.displayName ?? String(localized: "insights.card.unknown")
            colorToken = card?.colorToken ?? "gray"
        }
        let amountText = formatter.string(for: Money(amount: row.total, currency: currency))
        let countText = Self.countText(row.count)
        return InsightsRow(
            id: id, identifier: "insights.card.\(id)", title: title, icon: .card(colorToken: colorToken),
            amountText: amountText, shareText: nil, countText: countText,
            accessibilityLabel: Self.spoken([title, amountText, countText]), focus: focus
        )
    }

    // MARK: - Shares and counts

    /// A share (0 to 1) as a percentage rounded half away from zero to one decimal place, such as 33.3 for a third.
    /// Only used for display: totals and rows keep their exact `Decimal` values.
    static func roundedPercent(_ share: Decimal) -> Decimal {
        var scaled = share * 100
        var rounded = Decimal()
        NSDecimalRound(&rounded, &scaled, 1, .plain)
        return rounded
    }

    /// "0%", "33.3%", "35%" or "100%": a whole percent without a trailing ".0".
    func shareText(_ share: Decimal) -> String {
        (Self.roundedPercent(share) / 100).formatted(.percent.precision(.fractionLength(0...1)).locale(locale))
    }

    /// "33.3 percent" for VoiceOver.
    func spokenShareText(_ share: Decimal) -> String {
        let number = Self.roundedPercent(share).formatted(.number.precision(.fractionLength(0...1)).locale(locale))
        return String(localized: "insights.share.spoken \(number)")
    }

    /// "1 expense" or "4 expenses".
    static func countText(_ count: Int) -> String {
        String(localized: "insights.count \(count)")
    }

    /// Joins the parts of one VoiceOver label.
    static func spoken(_ parts: [String]) -> String {
        parts.joined(separator: ", ")
    }
}
