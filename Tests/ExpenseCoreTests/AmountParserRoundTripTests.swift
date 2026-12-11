import Foundation
import PropertyBased
import Testing
@testable import ExpenseCore

/// Feature: apple-pay-expense-tracker, Property 4: Amount parser round trip.
/// Validates: Requirements 7.1, 7.2, 7.4, 7.5, 7.10.
@Suite("Property 4: amount parser round trip")
struct AmountParserRoundTripTests {
    @Test func parsingWhatWasWrittenReturnsTheOriginalAmountAndCurrency() async {
        await propertyCheck(count: 500, input: AmountSpec.generator) { spec in
            let text = spec.text()
            let result = AmountParser().parse(text, defaultCurrency: spec.defaultCurrency)
            #expect(result == .success(Money(amount: spec.amount, currency: spec.currency)),
                    "text was '\(text)' (default \(spec.defaultCurrency))")
        }
    }

    @Test func omittingTheIndicatorUsesTheSuppliedDefaultCurrency() async {
        await propertyCheck(count: 500, input: AmountSpec.generator) { generated in
            var spec = generated
            spec.indicatorKind = 0
            let text = spec.text()
            let result = AmountParser().parse(text, defaultCurrency: spec.currency)
            #expect(result == .success(Money(amount: spec.amount, currency: spec.currency)), "text was '\(text)'")
        }
    }
}
