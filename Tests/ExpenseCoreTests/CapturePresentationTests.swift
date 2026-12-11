import Foundation
import PropertyBased
import Testing
@testable import ExpenseCore

@Suite("Capture presentation")
struct CapturePresentationTests {
    private let us = MoneyFormatter(locale: Locale(identifier: "en_US"))
    private let de = MoneyFormatter(locale: Locale(identifier: "de_DE"))

    @Test func validValuesAreFormattedAndTrimmed() {
        let money = Money(amount: Decimal(string: "1234.5")!, currency: .eur)
        let p = CapturePresentation(money: money, merchant: "  Lidl \n", cardName: " UBB ", formatter: us)
        #expect(p.amount == .formatted("€1,234.50"))
        #expect(p.merchant == .named("Lidl"))
        #expect(p.card == .named("UBB"))
    }

    @Test func missingAndBlankValuesBecomePlaceholders() {
        for blank in [nil, "", "   ", "\n\t "] as [String?] {
            let p = CapturePresentation(money: nil, merchant: blank, cardName: blank, formatter: us)
            #expect(p.amount == .needsReview)
            #expect(p.merchant == .unknown)
            #expect(p.card == .none)
        }
    }

    @Test func formattingFollowsTheLocaleOfTheFormatter() {
        let money = Money(amount: Decimal(string: "1234.5")!, currency: .eur)
        let a = CapturePresentation(money: money, merchant: nil, cardName: nil, formatter: us).amount
        let b = CapturePresentation(money: money, merchant: nil, cardName: nil, formatter: de).amount
        #expect(a != b)
        #expect(b == .formatted(de.string(for: money)))
    }

    @Test func expenseInitUsesTheExpenseFields() {
        let e = ExpenseSnapshot(money: Money(amount: 5, currency: .usd), merchant: "Cafe", paymentDate: Date(timeIntervalSince1970: 0))
        let p = CapturePresentation(expense: e, cardName: "Revolut", formatter: us)
        #expect(p.amount == .formatted("$5.00"))
        #expect(p.merchant == .named("Cafe"))
        #expect(p.card == .named("Revolut"))
    }
}

/// Feature: apple-pay-expense-tracker, capture presentation consistency.
/// Validates: Requirements 6.9, 9.2, 17.4.
@Suite("Capture presentation properties")
struct CapturePresentationPropertyTests {
    private static let locales = ["en_US", "de_DE", "bg_BG", "fr_FR", "ja_JP"].map(Locale.init(identifier:))
    private static let currencies: [CurrencyCode] = [.eur, .usd, .gbp, .bgn, CurrencyCode("JPY")!]
    private static let paddings = ["", " ", "\n", "\t  "]

    @Test func amountAlwaysMatchesTheFormatterAndMissingAlwaysNeedsReview() async {
        await propertyCheck(count: 300,
                            input: Gen.int(in: 1...10_000_000), Gen.int(in: 0...4), Gen.int(in: 0...4), Gen.bool) { cents, loc, cur, hasMoney in
            let formatter = MoneyFormatter(locale: Self.locales[loc])
            let money = Money(amount: Decimal(cents) / 100, currency: Self.currencies[cur])
            let p = CapturePresentation(money: hasMoney ? money : nil, merchant: nil, cardName: nil, formatter: formatter)
            if hasMoney {
                #expect(p.amount == .formatted(formatter.string(for: money)))
            } else {
                #expect(p.amount == .needsReview)
            }
        }
    }

    @Test func textIsNamedExactlyWhenNonBlankAndThenTrimmed() async {
        await propertyCheck(count: 300,
                            input: TestGen.name, Gen.int(in: 0...3), Gen.int(in: 0...3), Gen.bool) { name, left, right, blank in
            let core = blank ? "" : name
            let padded = Self.paddings[left] + core + Self.paddings[right]
            let p = CapturePresentation(money: nil, merchant: padded, cardName: padded)
            let trimmed = padded.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                #expect(p.merchant == .unknown)
                #expect(p.card == .none)
            } else {
                #expect(p.merchant == .named(trimmed))
                #expect(p.card == .named(trimmed))
            }
        }
    }

    @Test func diagnosticMessagesCarryOnlyFixedWordsFlagsAndCodes() async {
        let safe = try! Regex("^[a-z]+( [a-z]+)*( (code=-?[0-9]+|(amount|merchant|card)=(true|false)))*$")
        await propertyCheck(count: 300, input: Gen.int(in: -1000...1000), Gen.bool, Gen.bool, Gen.bool) { code, a, m, c in
            let events: [DiagnosticEvent] = [
                .storeOpenFailed(code: code), .storeSaveFailed(code: code),
                .captureSaved(hasAmount: a, hasMerchant: m, hasCard: c),
                .foregroundUnavailable, .notificationPostFailed(code: code), .staleNotificationOpened,
            ]
            for event in events {
                #expect(event.message.wholeMatch(of: safe) != nil, "\(event.message)")
            }
        }
    }
}
