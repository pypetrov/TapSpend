import Foundation
import Testing
@testable import ExpenseCore

private func dec(_ text: String) -> Decimal { Decimal(string: text, locale: Locale(identifier: "en_US_POSIX"))! }

private func parse(_ text: String, default code: CurrencyCode = .eur) -> Result<Money, AmountParseError> {
    AmountParser().parse(text, defaultCurrency: code)
}

@Suite("AmountParser examples")
struct AmountParserTests {
    // Requirement 7.6: the four documented formats are all 1234.56 EUR.
    @Test(arguments: ["1.234,56 €", "€1,234.56", "1 234,56 EUR", "1234.56"])
    func requiredFormats(text: String) {
        #expect(parse(text) == .success(Money(amount: dec("1234.56"), currency: .eur)))
    }

    // Requirement 7.3: the symbol table.
    @Test(arguments: [
        ("€5.00", CurrencyCode.eur), ("£5.00", .gbp), ("$5.00", .usd),
        ("5,00 лв", .bgn), ("5,00 лв.", .bgn), ("5,00 ЛВ.", .bgn),
        ("5,00 zł", .pln), ("5,00 Kč", .czk), ("500 Ft", .huf), ("5,00 lei", .ron), ("5,00 ₺", .tryLira),
    ])
    func symbolMapping(text: String, currency: CurrencyCode) {
        guard case .success(let money) = parse(text, default: .jpy) else {
            Issue.record("expected \(text) to parse"); return
        }
        #expect(money.currency == currency)
        #expect(money.amount > 0)
    }

    @Test func decomposedSymbolsStillMatch() {
        // "Kč" typed with a combining caron.
        #expect(parse("5,00 Kc\u{030C}") == .success(Money(amount: dec("5"), currency: .czk)))
    }

    @Test func isoCodesWorkInEitherPositionAndAnyCase() {
        #expect(parse("EUR 12.50") == .success(Money(amount: dec("12.5"), currency: .eur)))
        #expect(parse("12.50EUR") == .success(Money(amount: dec("12.5"), currency: .eur)))
        #expect(parse("12.50 usd", default: .eur) == .success(Money(amount: dec("12.5"), currency: .usd)))
        #expect(parse("bgn 3,40") == .success(Money(amount: dec("3.4"), currency: .bgn)))
    }

    @Test func noIndicatorUsesTheDefaultCurrency() {
        #expect(parse("12.50", default: .usd) == .success(Money(amount: dec("12.5"), currency: .usd)))
        #expect(parse("€12.50", default: .usd) == .success(Money(amount: dec("12.5"), currency: .eur)))
    }

    @Test func repeatedIndicatorsForTheSameCurrencyAreTolerated() {
        #expect(parse("€12.50 EUR") == .success(Money(amount: dec("12.5"), currency: .eur)))
    }

    @Test func differentCurrenciesFail() {
        #expect(parse("€12 USD") == .failure(.conflictingCurrencies([.eur, .usd])))
        #expect(parse("$5 £5") == .failure(.conflictingCurrencies([.gbp, .usd])))
    }

    @Test(arguments: ["", "   ", "abc", "€", "EUR", "no digits here"])
    func textWithoutDigitsFails(text: String) {
        if case .success = parse(text) { Issue.record("'\(text)' must not parse") }
    }

    @Test(arguments: ["0", "0.00", "0,00 €", "€0", "-5.00", "−5.00", "(5.00)", "€ -1,50"])
    func zeroNegativeAndAccountingFormsFail(text: String) {
        #expect(parse(text) == .failure(.notPositive), "for \(text)")
    }

    @Test func unrecognisedWordsAreRejected() {
        #expect(parse("12 apples") == .failure(.invalidCharacters("apples")))
        #expect(parse("5.00 XYZ") == .failure(.invalidCharacters("XYZ")))
        #expect(parse("12#50") == .failure(.invalidCharacters("#")))
    }

    @Test(arguments: ["1,2,3", "1.234.56", "12..50", "1,23,456", "12 34", ".50", "1.2.3.4", "1 234.567,89"])
    func malformedNumbersFail(text: String) {
        #expect(parse(text) == .failure(.malformedNumber), "for \(text)")
    }

    // Fraction-digit boundaries (requirement 7.4).
    @Test func twoDigitCurrencies() {
        #expect(parse("1,5") == .success(Money(amount: dec("1.5"), currency: .eur)))        // 1 digit: decimal
        #expect(parse("1,50") == .success(Money(amount: dec("1.5"), currency: .eur)))       // 2 digits: decimal
        #expect(parse("1,234") == .success(Money(amount: dec("1234"), currency: .eur)))     // 3 digits: grouping
        #expect(parse("1.234") == .success(Money(amount: dec("1234"), currency: .eur)))
        #expect(parse("1,234,567") == .success(Money(amount: dec("1234567"), currency: .eur)))
    }

    @Test func zeroDigitCurrencies() {
        #expect(parse("1,234 JPY") == .success(Money(amount: 1234, currency: .jpy)))
        #expect(parse("1.234 JPY") == .success(Money(amount: 1234, currency: .jpy)))
        #expect(parse("1234 JPY") == .success(Money(amount: 1234, currency: .jpy)))
        #expect(parse("12.5 JPY") == .failure(.malformedNumber))                             // no fraction allowed
    }

    @Test func threeDigitCurrencies() {
        let kwd = CurrencyCode("KWD")!
        #expect(parse("1.234 KWD") == .success(Money(amount: dec("1.234"), currency: kwd)))
        #expect(parse("1,234.567 KWD") == .success(Money(amount: dec("1234.567"), currency: kwd)))
        #expect(parse("1.234,567 KWD") == .success(Money(amount: dec("1234.567"), currency: kwd)))
        #expect(parse("12.5 KWD") == .success(Money(amount: dec("12.5"), currency: kwd)))
    }

    @Test func groupingVariants() {
        #expect(parse("1\u{00A0}234,56\u{00A0}€") == .success(Money(amount: dec("1234.56"), currency: .eur)))
        #expect(parse("1\u{202F}234,56 €") == .success(Money(amount: dec("1234.56"), currency: .eur)))
        #expect(parse("1'234.56 CHF") == .success(Money(amount: dec("1234.56"), currency: .chf)))
        #expect(parse("1’234.56 CHF") == .success(Money(amount: dec("1234.56"), currency: .chf)))
        #expect(parse("12 345 678,90 лв.") == .success(Money(amount: dec("12345678.9"), currency: .bgn)))
    }

    @Test func smallAndLargeAmounts() {
        #expect(parse("0,01 €") == .success(Money(amount: dec("0.01"), currency: .eur)))
        #expect(parse("0.5") == .success(Money(amount: dec("0.5"), currency: .eur)))
        #expect(parse("999999999999.99") == .success(Money(amount: dec("999999999999.99"), currency: .eur)))
        #expect(parse(String(repeating: "9", count: 60)) == .failure(.tooLarge))
    }

    // Wallet text can carry invisible direction marks and isolates around the amount.
    @Test(arguments: [
        "\u{200E}€12.50", "€12.50\u{200E}", "\u{200F}€12.50\u{200F}", "\u{2066}€12.50\u{2069}",
        "\u{202A}€12.50\u{202C}", "\u{FEFF}€12.50", "€12\u{200B}.50",
    ])
    func invisibleFormattingCharactersAreIgnored(text: String) {
        #expect(parse(text) == .success(Money(amount: dec("12.5"), currency: .eur)))
    }
    @Test func invisibleFormattingCharactersAroundBulgarianLevaAreIgnored() {
        #expect(parse("\u{200F}12,50 лв.\u{200E}") == .success(Money(amount: dec("12.5"), currency: .bgn)))
    }
    @Test func textThatIsOnlyInvisibleCharactersHasNoDigits() {
        #expect(parse("\u{200E}\u{2066}\u{2069}") == .failure(.noDigits))
    }
    @Test func surroundingWhitespaceIsIgnored() {
        #expect(parse("  €12.50\n") == .success(Money(amount: dec("12.5"), currency: .eur)))
    }
}
