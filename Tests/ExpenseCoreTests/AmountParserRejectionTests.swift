import Foundation
import PropertyBased
import Testing
@testable import ExpenseCore

/// Feature: apple-pay-expense-tracker, Property 5: Invalid amount rejection.
/// Validates: Requirements 7.7, 7.8, 7.9.
@Suite("Property 5: invalid amount rejection")
struct AmountParserRejectionTests {
    /// Building blocks for text that can never contain a digit.
    static let digitFreePieces: [String] = [
        "a", "bc", "€", "£", "$", " ", ".", ",", "'", "-", "лв", "лв.", "EUR", "x", "!", "(", ")",
        "lei", "Ft", "\u{00A0}", "zł", "₺", "USD", "no amount",
    ]

    static let digitFreeText = Gen.int(in: 0...(digitFreePieces.count - 1))
        .array(of: 0...10)
        .map { indexes in indexes.map { digitFreePieces[$0] }.joined() }

    @Test func textWithoutDigitsNeverParses() async {
        await propertyCheck(count: 500, input: Self.digitFreeText) { text in
            let result = AmountParser().parse(text, defaultCurrency: .eur)
            if case .success(let money) = result { Issue.record("'\(text)' parsed as \(money)") }
        }
    }

    @Test func zeroAndNegativeAmountsNeverParse() async {
        await propertyCheck(count: 500, input: AmountSpec.generator, Gen.int(in: 0...5)) { spec, variant in
            let zero = spec.fractionDigits > 0 ? "0" + spec.decimalSeparator + String(repeating: "0", count: spec.fractionDigits) : "0"
            let text: String
            switch variant {
            case 0: text = spec.text(wrapping: zero)
            case 1: text = spec.text(wrapping: spec.numberText(negativeSign: "-"))
            case 2: text = spec.text(wrapping: spec.numberText(negativeSign: "\u{2212}"))
            case 3: text = spec.text(wrapping: "(" + spec.numberText() + ")")
            case 4: text = spec.text(wrapping: "0")
            default: text = spec.text(wrapping: "-0")
            }
            let result = AmountParser().parse(text, defaultCurrency: spec.defaultCurrency)
            if case .success(let money) = result { Issue.record("'\(text)' parsed as \(money)") }
        }
    }

    @Test func differentCurrencyIndicatorsNeverParse() async {
        let count = AmountSpec.currencies.count
        let generator = zip(
            Gen.int(in: 0...(count - 1)), Gen.int(in: 1...(count - 1)),
            Gen.int(in: 0...1), Gen.int(in: 0...1), Gen.int(in: 0...2)
        )
        await propertyCheck(count: 500, input: generator) { first, offset, kindA, kindB, layout in
            let a = AmountSpec.currencies[first]
            let b = AmountSpec.currencies[(first + offset) % count]
            func indicator(_ code: CurrencyCode, _ kind: Int) -> String {
                if kind == 1 { return code.rawValue }
                return CurrencyMetadata.symbols.first { $0.code == code }?.symbol ?? code.rawValue
            }
            let one = indicator(a, kindA), two = indicator(b, kindB)
            let text: String
            switch layout {
            case 0: text = "\(one) 12.50 \(two)"
            case 1: text = "\(one)12.50\(two)"
            default: text = "\(one) \(two) 12.50"
            }
            let result = AmountParser().parse(text, defaultCurrency: .eur)
            guard case .failure(.conflictingCurrencies(let codes)) = result else {
                Issue.record("'\(text)' should report conflicting currencies, got \(result)")
                return
            }
            #expect(Set(codes) == Set([a, b]))
        }
    }
}
