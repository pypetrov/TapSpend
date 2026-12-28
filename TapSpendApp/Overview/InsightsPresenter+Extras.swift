import ExpenseCore
import Foundation

extension InsightsPresenter {
    /// The average per day, the change from the preceding period and the top merchants of one currency,
    /// written as text (requirements 27.14 to 27.16). `comparison` carries both totals of the currency.
    func extras(
        currency: CurrencyCode, comparison: PeriodComparison, average: Decimal, merchants: [MerchantRow]
    ) -> InsightsExtrasText {
        func money(_ amount: Decimal) -> String { formatter.string(for: Money(amount: amount, currency: currency)) }
        let averageText = money(average)
        let previousText = money(comparison.previous)
        let change: String
        let difference = comparison.difference
        switch ChangeDirection(difference: difference, currency: currency) {
        case .more: change = String(localized: "insights.change.up \(money(difference))")
        case .less: change = String(localized: "insights.change.down \(money(-difference))")
        case .same: change = String(localized: "insights.change.same")
        }
        return InsightsExtrasText(
            averageText: averageText,
            averageAccessibilityLabel: Self.spoken([String(localized: "insights.average.title"), averageText]),
            previousText: previousText,
            changeText: change,
            changeAccessibilityLabel: Self.spoken([change, String(localized: "insights.previous \(previousText)")]),
            merchantRows: merchants.map { merchantRow($0, currency: currency) }
        )
    }

    func merchantRow(_ row: MerchantRow, currency: CurrencyCode) -> InsightsRow {
        // Spaces would make an identifier awkward, and the normalized name is unique per merchant.
        let id = row.normalized.replacingOccurrences(of: " ", with: "-")
        let amountText = formatter.string(for: Money(amount: row.total, currency: currency))
        let countText = Self.countText(row.count)
        return InsightsRow(
            id: id, identifier: "insights.merchant.\(currency.rawValue).\(id)", title: row.label, icon: .merchant,
            amountText: amountText, shareText: nil, countText: countText,
            accessibilityLabel: Self.spoken([row.label, amountText, countText]),
            focus: ActivityFocus(search: row.label)
        )
    }
}
