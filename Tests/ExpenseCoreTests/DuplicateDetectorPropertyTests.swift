import Foundation
import PropertyBased
import Testing
@testable import ExpenseCore

/// Feature: apple-pay-expense-tracker, Property 7: Duplicate predicate equivalence.
/// Validates: Requirements 6.8.
@Suite("Property 7: duplicate predicate equivalence")
struct DuplicateDetectorPropertyTests {
    private static let base = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func detectionMatchesTheSpecifiedPredicate() async {
        // Offsets are in half-seconds. Half the cases sit on or next to a boundary (-0.5 s, 0 s, 0.5 s,
        // 59.5 s, 60 s, 60.5 s) so both ends of the 0...60 s window are exercised every run.
        let boundaries = [-1, 0, 1, 119, 120, 121]
        let offsets = zip(Gen.bool, Gen.int(in: -20...260), Gen.int(in: 0...(boundaries.count - 1)))
            .map { (t: (Bool, Int, Int)) -> Int in t.0 ? boundaries[t.2] : t.1 }
        let priorShape = zip(TestGen.uuid.optional, Gen.int(in: 0...3), Gen.int(in: 0...3))     // card, money kind, merchant kind
        // Differs in card / money / merchant. Half the cases are identical apart from the time, so the
        // window itself decides the outcome.
        let differences = zip(Gen.bool, Gen.bool, Gen.bool, Gen.bool)
            .map { (t: (Bool, Bool, Bool, Bool)) -> (Bool, Bool, Bool) in t.0 ? (false, false, false) : (t.1, t.2, t.3) }
        await propertyCheck(count: 500, input: priorShape, differences, offsets) { shape, differs, halfSeconds in
            let (card, moneyKind, merchantKind) = shape
            let money: Money? = moneyKind == 0 ? nil
                : Money(amount: Decimal(moneyKind) * Decimal(string: "2.5")!, currency: moneyKind == 3 ? .usd : .eur)
            let merchant: String? = merchantKind == 0 ? nil : ["Lidl", "Billa", "Shell"][merchantKind - 1]

            let prior = ExpenseSnapshot(money: money, merchant: merchant, paymentDate: Self.base, cardID: card)

            // The candidate copies the prior, then changes exactly the fields flagged as different.
            let candidateCard: UUID? = differs.0 ? (card == nil ? UUID() : nil) : card
            let candidateMoney: Money? = differs.1
                ? (money.map { Money(amount: $0.amount + 1, currency: $0.currency) } ?? Money(amount: 1, currency: .eur))
                : money
            let candidateMerchant: String? = differs.2 ? (merchant.map { $0 + " Extra" } ?? "Lidl") : merchant.map { " " + $0.uppercased() + " " }
            let delta = TimeInterval(halfSeconds) / 2
            let candidate = ExpenseSnapshot(money: candidateMoney, merchant: candidateMerchant,
                                            paymentDate: Self.base.addingTimeInterval(delta), cardID: candidateCard)

            let expected = delta >= 0 && delta <= 60 && !differs.0 && !differs.1 && !differs.2
            #expect(DuplicateDetector().isPossibleDuplicate(candidate, of: prior) == expected,
                    "delta \(delta)s differs \(differs)")
        }
    }
}
