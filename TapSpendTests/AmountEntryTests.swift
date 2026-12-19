import ExpenseCore
import Foundation
import PropertyBased
import Testing
@testable import TapSpend
/// The text an amount field shows for a stored amount (requirements 12.5 and 17.4), and that it reads back exactly.
@Suite("Amount entry text")
struct AmountEntryTests {
    private func money(_ text: String, _ currency: CurrencyCode) -> Money {
        Money(amount: DecimalCodec.decode(text)!, currency: currency)
    }
    @Test func theTextUsesTheLocalesDecimalSeparatorAndTheCurrencysFractionDigits() {
        let euro = money("12.5", .eur)
        #expect(AmountEntry.editableText(for: euro, locale: Locale(identifier: "en_US")) == "12.50")
        #expect(AmountEntry.editableText(for: euro, locale: Locale(identifier: "de_DE")) == "12,50")
        #expect(AmountEntry.editableText(for: euro, locale: Locale(identifier: "bg_BG")) == "12,50")
        #expect(AmountEntry.editableText(for: money("1500", .jpy), locale: Locale(identifier: "en_US")) == "1500")
        #expect(AmountEntry.editableText(for: money("1.5", CurrencyCode("KWD")!), locale: Locale(identifier: "en_US")) == "1.500")
    }
    @Test func aLargeAmountIsNotGroupedOrRounded() {
        let big = money("1234567.89", .eur)
        #expect(AmountEntry.editableText(for: big, locale: Locale(identifier: "en_US")) == "1234567.89")
    }
    @Test func aLocaleWithAnotherSeparatorFallsBackToAPoint() {
        // Arabic locales use "٫", which the amount parser does not read.
        let text = AmountEntry.editableText(for: money("12.5", .eur), locale: Locale(identifier: "ar_EG"))
        #expect(text == "12.50")
    }
    /// Feature: apple-pay-expense-tracker, editing an amount. Validates: Requirements 12.5, 17.5.
    @Test func everyStoredAmountReadsBackToTheSameMoney() async {
        let currencies: [CurrencyCode] = [.eur, .usd, .bgn, .huf, .jpy, .chf, CurrencyCode("KWD")!]
        let locales = ["en_US", "de_DE", "bg_BG", "fr_FR", "ar_EG"].map(Locale.init(identifier:))
        await propertyCheck(
            count: 300,
            input: zip(zip(Gen.int(in: 1...999_999_999), Gen.int(in: 0...999)), Gen.int(in: 0...(currencies.count * locales.count - 1)))
        ) { amount, choice in
            let currency = currencies[choice % currencies.count]
            let locale = locales[choice / currencies.count]
            let digits = CurrencyMetadata.fractionDigits(for: currency)
            let fraction = String(format: "%03d", amount.1).prefix(digits)
            let exact = DecimalCodec.decode(digits > 0 ? "\(amount.0).\(fraction)" : "\(amount.0)")!
            let original = Money(amount: exact, currency: currency)
            let text = AmountEntry.editableText(for: original, locale: locale)
            #expect(AmountEntry.parse(text, defaultCurrency: currency) == .success(original), "\(text) \(currency) \(locale.identifier)")
        }
    }
}
