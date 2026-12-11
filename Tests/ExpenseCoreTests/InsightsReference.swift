import Foundation
import PropertyBased
@testable import ExpenseCore

/// A deliberately simple, independent implementation of the insights rules (requirement 14),
/// written with plain loops. The property tests compare the real aggregator against it.
struct InsightsReference {
    struct Totals { var total: Decimal = 0; var count = 0 }

    let matching: [ExpenseSnapshot]
    let currencies: [CurrencyCode]
    let totalByCurrency: [CurrencyCode: Totals]
    let categoryByCurrency: [CurrencyCode: [CategoryRowKey: Totals]]
    let cardByCurrency: [CurrencyCode: [CardRowKey: Totals]]

    init(expenses: [ExpenseSnapshot], query: InsightsQuery) {
        var matching: [ExpenseSnapshot] = []
        for expense in expenses {
            guard expense.paymentDate >= query.interval.start, expense.paymentDate < query.interval.end else { continue }
            if let card = query.cardID, expense.cardID != card { continue }
            if let category = query.categoryID, expense.categoryID != category { continue }
            matching.append(expense)
        }
        self.matching = matching

        var totals: [CurrencyCode: Totals] = [:]
        var categories: [CurrencyCode: [CategoryRowKey: Totals]] = [:]
        var cards: [CurrencyCode: [CardRowKey: Totals]] = [:]
        for expense in matching {
            guard let money = expense.money else { continue }          // no amount: counts toward nothing
            totals[money.currency, default: Totals()].total += money.amount
            totals[money.currency, default: Totals()].count += 1

            let categoryKey: CategoryRowKey = expense.categoryID.map { .category($0) } ?? .uncategorized
            categories[money.currency, default: [:]][categoryKey, default: Totals()].total += money.amount
            categories[money.currency, default: [:]][categoryKey, default: Totals()].count += 1

            let cardKey: CardRowKey = expense.cardID.map { .card($0) } ?? .unknown
            cards[money.currency, default: [:]][cardKey, default: Totals()].total += money.amount
            cards[money.currency, default: [:]][cardKey, default: Totals()].count += 1
        }
        self.totalByCurrency = totals
        self.categoryByCurrency = categories
        self.cardByCurrency = cards
        self.currencies = totals.keys.sorted()
    }
}

/// Generators for expenses and queries used by the insights properties.
enum InsightsGen {
    static let categories: [UUID] = (0..<4).map { _ in UUID() }
    static let cards: [UUID] = (0..<3).map { _ in UUID() }
    static let currencies: [CurrencyCode] = [.eur, .usd, .bgn]
    static let base = Date(timeIntervalSince1970: 1_800_000_000)

    /// An expense inside roughly 60 days after `base`. Amount, card and category may each be missing.
    static let expense = zip(
        zip(Gen.int(in: 0...(60 * 24 * 60)),                 // minutes after base
            Gen.int(in: 0...9),                              // 0 means "no amount"
            Gen.int(in: 1...200_000),                        // amount in cents
            Gen.int(in: 0...2)),                             // currency
        zip(Gen.int(in: 0...3),                              // 3 means "no card"
            Gen.int(in: 0...4),                              // 4 means "pending"
            TestGen.uuid)
    ).map { (first: (Int, Int, Int, Int), second: (Int, Int, UUID)) -> ExpenseSnapshot in
        let amount: Money? = first.1 == 0 ? nil
            : Money(amount: Decimal(sign: .plus, exponent: -2, significand: Decimal(first.2)), currency: currencies[first.3])
        return ExpenseSnapshot(
            id: second.2, money: amount,
            paymentDate: base.addingTimeInterval(TimeInterval(first.0) * 60),
            cardID: second.0 == 3 ? nil : cards[second.0],
            categoryID: second.1 == 4 ? nil : categories[second.1]
        )
    }

    /// A query over a window whose edges fall on whole minutes, like the expenses, so payments
    /// landing exactly on the start or end instant are common. Optional card and category filters.
    static let query = zip(
        Gen.int(in: -3 * 1_440 ... 40 * 1_440),              // window start in minutes relative to base
        Gen.int(in: 1...45 * 1_440),                         // window length in minutes
        Gen.int(in: 0...3),                                  // 3 means "all cards"
        Gen.int(in: 0...4)                                   // 4 means "all categories"
    ).map { (t: (Int, Int, Int, Int)) -> InsightsQuery in
        let start = base.addingTimeInterval(TimeInterval(t.0) * 60)
        return InsightsQuery(
            interval: DateInterval(start: start, end: start.addingTimeInterval(TimeInterval(t.1) * 60)),
            cardID: t.2 == 3 ? nil : cards[t.2],
            categoryID: t.3 == 4 ? nil : categories[t.3]
        )
    }
}
