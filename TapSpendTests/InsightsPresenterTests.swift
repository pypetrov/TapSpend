import ExpenseCore
import Foundation
import Testing
@testable import TapSpend

/// Requirements 14.4, 14.5, 14.7 and 17.6: how the aggregator's exact results are written for the
/// Overview. The shares are rounded for display only; the amounts stay exact.
@Suite("Insights presenter")
struct InsightsPresenterTests {
    private static let locale = Locale(identifier: "en_US")
    private static let day = Date(timeIntervalSince1970: 1_800_000_000)
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()
    private static let month = DateInterval(
        start: Date(timeIntervalSince1970: 1_798_761_600), end: Date(timeIntervalSince1970: 1_801_440_000))

    private let groceries = CategorySnapshot(
        id: UUID(), builtInKey: "groceries", name: "Groceries", symbolName: "cart", colorToken: "green")
    private let revolut = CardSnapshot(id: UUID(), walletName: "Revolut Visa", colorToken: "purple")

    private func decimal(_ text: String) -> Decimal { Decimal(string: text, locale: Locale(identifier: "en_US_POSIX"))! }

    private func expense(_ amount: String?, currency: CurrencyCode = .eur, category: UUID? = nil, card: UUID? = nil) -> ExpenseSnapshot {
        ExpenseSnapshot(
            money: amount.map { Money(amount: decimal($0), currency: currency) },
            paymentDate: Self.day, cardID: card, categoryID: category)
    }

    private func sections(_ expenses: [ExpenseSnapshot], presenter: InsightsPresenter) -> [InsightsSection] {
        let snapshot = InsightsAggregator().aggregate(
            expenses: expenses, query: InsightsQuery(interval: Self.month), calendar: Self.calendar)
        return presenter.sections(for: snapshot)
    }

    // MARK: - Share rounding

    @Test func sharesAreRoundedForDisplayOnly() {
        let presenter = InsightsPresenter(locale: Self.locale)
        let cases: [(Decimal, String, String)] = [
            (0, "0%", "0"), (1, "100%", "100"), (Decimal(1) / 3, "33.3%", "33.3"), (Decimal(2) / 3, "66.7%", "66.7"),
            (decimal("0.35"), "35%", "35"), (decimal("0.355"), "35.5%", "35.5"), (decimal("0.3549"), "35.5%", "35.5"),
            (decimal("0.0004"), "0%", "0"),
        ]
        for (share, text, number) in cases {
            #expect(presenter.shareText(share) == text, "\(share)")
            #expect(presenter.spokenShareText(share) == "\(number) percent", "\(share)")
        }
    }

    // MARK: - Rows

    @Test func aRowReadsAsOneLabelWithNameAmountShareAndCount() throws {
        let presenter = InsightsPresenter(locale: Self.locale, categories: [groceries.id: groceries])
        let expenses = ["10", "10", "10", "5"].map { expense($0, category: groceries.id) }
            + [expense("65", category: UUID())]
        let result = sections(expenses, presenter: presenter)
        let row = try #require(result.first?.categoryRows.first { $0.id == "groceries" })
        #expect(row.accessibilityLabel == "Groceries, €35.00, 35 percent, 4 expenses")
        #expect(row.identifier == "insights.category.groceries")
        #expect(row.shareText == "35%")
        #expect(row.icon == .category(symbolName: "cart", colorToken: "green"))
    }

    @Test func aCategoryOrCardThatCannotBeFoundStillGetsARow() throws {
        let presenter = InsightsPresenter(locale: Self.locale)
        let lost = UUID()
        let result = sections([expense("8.00", category: lost, card: lost)], presenter: presenter)
        let category = try #require(result.first?.categoryRows.first)
        let card = try #require(result.first?.cardRows.first)
        #expect(category.title == "Unknown category" && category.amountText == "€8.00")
        #expect(card.title == "Unknown card" && card.identifier == "insights.card.\(lost.uuidString)")
    }

    @Test func pendingPaymentsAndCardlessExpensesGetTheirOwnRows() throws {
        let presenter = InsightsPresenter(locale: Self.locale, categories: [groceries.id: groceries], cards: [revolut.id: revolut])
        let result = sections(
            [expense("10.00", category: groceries.id, card: revolut.id), expense("2.50")], presenter: presenter)
        let section = try #require(result.first)
        #expect(section.categoryRows.map(\.title) == ["Groceries", "Uncategorized"])
        #expect(section.categoryRows.last?.identifier == "insights.category.uncategorized")
        #expect(section.cardRows.map(\.title) == ["Revolut Visa", "Unknown card"])
        #expect(section.cardRows.last?.identifier == "insights.card.unknown")
        #expect(section.cardRows.allSatisfy { $0.shareText == nil })
    }

    @Test func categoryRowsCarryTheDonutSizeAndCardRowsDoNot() throws {
        let presenter = InsightsPresenter(locale: Self.locale, categories: [groceries.id: groceries], cards: [revolut.id: revolut])
        let result = try #require(sections([expense("12.50", category: groceries.id, card: revolut.id), expense("7.25")], presenter: presenter).first)
        #expect(result.categoryRows.map(\.plotValue) == [12.5, 7.25])
        #expect(result.cardRows.allSatisfy { $0.plotValue == nil })
    }
    @Test func totalsAreExactDecimals() throws {
        let presenter = InsightsPresenter(locale: Self.locale)
        // 0.10 + 0.20 is not 0.30 in binary floating point.
        let result = sections([expense("0.10"), expense("0.20")], presenter: presenter)
        let section = try #require(result.first)
        #expect(section.totalText == "€0.30" && section.countText == "2 expenses")
        #expect(section.totalAccessibilityLabel == "Total, €0.30, 2 expenses")
    }

    @Test func oneExpenseIsSingular() throws {
        let result = sections([expense("1.00")], presenter: InsightsPresenter(locale: Self.locale))
        #expect(result.first?.countText == "1 expense")
    }

    // MARK: - Wording

    @Test func everyInsightsKeyResolvesToRealText() {
        for key in InsightsText.catalogKeys {
            let value = Bundle.main.localizedString(forKey: key, value: "MISSING", table: nil)
            #expect(value != "MISSING" && value != key, "\(key)")
        }
    }
}
