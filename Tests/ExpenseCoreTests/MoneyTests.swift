import Foundation
import Testing
@testable import ExpenseCore

@Suite("Money foundation")
struct MoneyTests {
    @Test func currencyCodesAreValidated() {
        #expect(CurrencyCode(rawValue: "EUR") == .eur)
        #expect(CurrencyCode(rawValue: "eur") == nil)       // raw values must already be uppercase
        #expect(CurrencyCode("eur") == .eur)                // convenience init uppercases
        #expect(CurrencyCode(rawValue: "EU") == nil)
        #expect(CurrencyCode(rawValue: "EURO") == nil)
        #expect(CurrencyCode(rawValue: "E1R") == nil)
        #expect(CurrencyCode(rawValue: "ЕУР") == nil)       // Cyrillic lookalikes
    }

    @Test func currencyCodeDecodingRejectsInvalidValues() throws {
        let decoder = JSONDecoder()
        #expect(try decoder.decode(CurrencyCode.self, from: Data("\"BGN\"".utf8)) == .bgn)
        #expect(throws: DecodingError.self) { try decoder.decode(CurrencyCode.self, from: Data("\"bgn\"".utf8)) }
    }

    @Test func fractionDigitsCoverZeroTwoAndThree() {
        #expect(CurrencyMetadata.fractionDigits(for: .jpy) == 0)
        #expect(CurrencyMetadata.fractionDigits(for: .eur) == 2)
        #expect(CurrencyMetadata.fractionDigits(for: CurrencyCode("KWD")!) == 3)
        #expect(CurrencyMetadata.fractionDigits(for: CurrencyCode("XXX")!) == 2)
    }

    @Test func settingsCurrenciesAreAllKnown() {
        for code in CurrencyMetadata.selectableInSettings { #expect(CurrencyMetadata.isKnown(code)) }
        #expect(CurrencyMetadata.selectableInSettings.first == .eur)
    }

    @Test(arguments: [
        ("0", "0"), ("1", "1"), ("1234.5", "1234.5"), ("1234.50", "1234.5"),
        ("0.01", "0.01"), ("12345678901234567890.12", "12345678901234567890.12"),
        ("-7.25", "-7.25"), ("007.50", "7.5"),
    ])
    func decimalCodecNormalises(input: String, canonical: String) throws {
        let value = try #require(DecimalCodec.decode(input))
        #expect(DecimalCodec.encode(value) == canonical)
        #expect(DecimalCodec.decode(canonical) == value)
    }

    @Test(arguments: ["", "abc", "1,5", "1.", ".5", "1e3", "+5", " 5", "5 ", "1.2.3", "--1", "١٢٣"])
    func decimalCodecRejectsNonCanonicalText(input: String) {
        #expect(DecimalCodec.decode(input) == nil)
    }

    @Test func decimalCodecNeverUsesAnExponent() {
        let huge = Decimal(string: "123456789012345678901234567890")!
        #expect(!DecimalCodec.encode(huge).contains("e"))
        #expect(!DecimalCodec.encode(huge).lowercased().contains("e"))
        #expect(DecimalCodec.decode(DecimalCodec.encode(huge)) == huge)
    }

    @Test func formattingUsesTheLocaleButNeverChangesTheValue() {
        let money = Money(amount: Decimal(string: "1234.56")!, currency: .eur)
        let us = MoneyFormatter(locale: Locale(identifier: "en_US")).string(for: money)
        #expect(us == "€1,234.56")
        let de = MoneyFormatter(locale: Locale(identifier: "de_DE")).string(for: money)
            .replacingOccurrences(of: "\u{00A0}", with: " ").replacingOccurrences(of: "\u{202F}", with: " ")
        #expect(de == "1.234,56 €")
        #expect(money.amount == Decimal(string: "1234.56")!)
    }

    @Test func formattingUsesTheMoneysOwnCurrency() {
        let yen = Money(amount: 1500, currency: .jpy)
        let text = MoneyFormatter(locale: Locale(identifier: "en_US")).string(for: yen)
        #expect(text.contains("1,500"))
        #expect(!text.contains("."))
    }

    @Test func expenseSnapshotDerivesTheMerchantKeyAndPendingState() {
        let expense = ExpenseSnapshot(merchant: "  Café   Nero ", paymentDate: Date(timeIntervalSince1970: 0))
        #expect(expense.normalizedMerchant == "cafe nero")
        #expect(expense.isPending)
        var filed = expense
        filed.categoryID = UUID()
        #expect(!filed.isPending)
    }
}
