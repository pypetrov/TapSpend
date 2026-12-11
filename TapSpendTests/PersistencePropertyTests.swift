import ExpenseCore
import Foundation
import PropertyBased
import Testing
@testable import TapSpend

private let base = Date(timeIntervalSince1970: 1_800_000_000)
private let groceries = CategoryCatalog.category(forKey: "groceries")!.id

/// Feature: apple-pay-expense-tracker, Property 10: Discard/undo round trip.
/// Validates: Requirements 10.14.
@Suite("Property 10: discard and undo round trip")
struct DiscardUndoPropertyTests {
    private static let merchants: [String?] = [nil, "", "  ", "Lidl", "  Кауфланд  ", "Café Niño", "A&B 24/7", "😀 Shop"]
    private static let cards: [String?] = [nil, "UBB Visa", "Revolut", "ДСК Master", "  "]
    private static let wallets: [String?] = [nil, "Apple Pay", "Wallet"]
    private static let amounts: [String?] = [nil, "", "abc", "12.50", "0.99", "1 234,56 лв", "€7", "1000000.00", "0"]

    @Test func discardingThenRestoringAPendingPaymentReturnsEveryOriginalValue() async throws {
        let preferences = TestStore.isolatedPreferences()
        let controller = try await TestStore.make(preferences: preferences)
        defer { TestStore.destroy(controller) }
        let repository = CoreDataRepository(controller: controller, preferences: preferences)

        let input = zip(
            Gen.int(in: 0...(Self.merchants.count - 1)), Gen.int(in: 0...(Self.cards.count - 1)),
            Gen.int(in: 0...(Self.wallets.count - 1)), Gen.int(in: 0...(Self.amounts.count - 1))
        )
        await propertyCheck(count: 120, input: zip(input, Gen.int(in: 0...100_000))) { fields, offset in
            do {
                let when = base.addingTimeInterval(Double(offset) * 7)
                let receipt = try await repository.capture(
                    CapturedPaymentInput(amount: Self.amounts[fields.3], merchant: Self.merchants[fields.0],
                                         cardName: Self.cards[fields.1], walletLabel: Self.wallets[fields.2]),
                    at: when, defaultCurrency: .eur)
                let original = receipt.expense
                let stored = try await repository.expense(id: original.id)
                #expect(stored == original)

                let discarded = try await repository.discard(id: original.id)
                #expect(discarded == original)
                #expect(try await repository.expense(id: original.id) == nil)

                try await repository.restore(discarded)
                let restored = try await repository.expense(id: original.id)
                #expect(restored == original)
                #expect(restored?.isPending == true)
            } catch {
                Issue.record("unexpected error: \(error)")
            }
        }
    }
}

/// Feature: apple-pay-expense-tracker, Property 15: Exact decimal persistence round trip.
/// Validates: Requirements 17.5.
@Suite("Property 15: exact decimal persistence")
struct DecimalPersistencePropertyTests {
    private static let currencies: [CurrencyCode] = [
        .eur, .usd, .gbp, .bgn, .pln, .czk, .huf, .ron, .tryLira, .chf, .jpy,
        CurrencyCode("KWD")!, CurrencyCode("BHD")!, CurrencyCode("ISK")!,
    ]

    /// A positive decimal with 1 to 30 significant digits and the currency's number of fraction digits.
    static func amount(digits: [Int], currency: CurrencyCode) -> Decimal {
        var text = digits.map(String.init).joined()
        text = String(text.drop(while: { $0 == "0" }))
        if text.isEmpty { text = "1" }
        let places = CurrencyMetadata.fractionDigits(for: currency)
        if places > 0 {
            while text.count <= places { text = "0" + text }
            text.insert(".", at: text.index(text.endIndex, offsetBy: -places))
        }
        var value = Decimal(string: text, locale: Locale(identifier: "en_US_POSIX"))!
        if value == 0 { value = Decimal(string: places > 0 ? "0.\(String(repeating: "0", count: places - 1))1" : "1", locale: Locale(identifier: "en_US_POSIX"))! }
        return value
    }

    @Test func everyGeneratedAmountComesBackExactlyFromTheStore() async throws {
        let preferences = TestStore.isolatedPreferences()
        let controller = try await TestStore.make(preferences: preferences)
        defer { TestStore.destroy(controller) }
        let repository = CoreDataRepository(controller: controller, preferences: preferences)

        // Mostly short amounts, with a tail of long ones close to the storage limit.
        let digits = Gen.int(in: 0...9).array(of: 1...30)
        let input = zip(Gen.int(in: 0...(Self.currencies.count - 1)), digits)
        await propertyCheck(count: 600, input: input) { currencyIndex, digits in
            let currency = Self.currencies[currencyIndex]
            let value = Self.amount(digits: digits, currency: currency)
            do {
                let saved = try await repository.saveManual(
                    ExpenseDraft(money: Money(amount: value, currency: currency), categoryID: groceries, paymentDate: base),
                    at: base)
                let fetched = try await repository.expense(id: saved.id)
                #expect(fetched?.money?.amount == value)
                #expect(fetched?.money?.currency == currency)
                #expect(fetched?.money == Money(amount: value, currency: currency))
            } catch {
                Issue.record("unexpected error for \(value) \(currency): \(error)")
            }
        }
    }
}
