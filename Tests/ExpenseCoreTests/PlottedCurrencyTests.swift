import Foundation
import Testing
@testable import ExpenseCore

/// Requirement 33.4: which currency the Activity chart plots.
@Suite("Plotted currency of the Activity chart")
struct PlottedCurrencyTests {
    private func expense(_ currency: CurrencyCode?) -> ExpenseSnapshot {
        ExpenseSnapshot(
            id: UUID(), money: currency.map { Money(amount: 1, currency: $0) },
            paymentDate: InsightsGen.base, cardID: nil, categoryID: nil)
    }

    @Test func theDefaultCurrencyWinsWhenPresentEvenWithFewerPayments() {
        let expenses = [.usd, .usd, .usd, .eur].map(expense)
        #expect(PlottedCurrency.choose(from: expenses, defaultCurrency: .eur) == .eur)
    }

    @Test func otherwiseTheCurrencyWithTheMostPaymentsWinsAndATieGoesToTheLowerCode() {
        let usdMost = [.usd, .usd, .bgn].map(expense)
        #expect(PlottedCurrency.choose(from: usdMost, defaultCurrency: .eur) == .usd)
        let tie = [.usd, .bgn].map(expense)
        #expect(PlottedCurrency.choose(from: tie, defaultCurrency: .eur) == .bgn)
        #expect(PlottedCurrency.choose(from: tie.reversed(), defaultCurrency: .eur) == .bgn)
    }

    @Test func paymentsWithoutAnAmountCountForNothing() {
        #expect(PlottedCurrency.choose(from: [nil, nil].map(expense), defaultCurrency: .eur) == nil)
        #expect(PlottedCurrency.choose(from: [nil, .usd].map(expense), defaultCurrency: .eur) == .usd)
        #expect(PlottedCurrency.choose(from: [], defaultCurrency: .eur) == nil)
    }
}
