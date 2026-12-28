import Foundation
import PropertyBased
import Testing
@testable import ExpenseCore

/// Requirement 37.6: the direction a Change_Badge shows.
@Suite("Change direction")
struct ChangeDirectionTests {
    @Test func theSignOfTheExactDifferenceGivesTheDirection() {
        #expect(ChangeDirection(difference: Decimal(string: "0.01")!) == .more)
        #expect(ChangeDirection(difference: Decimal(string: "-0.01")!) == .less)
        #expect(ChangeDirection(difference: 0) == .same)
        #expect(ChangeDirection(difference: Decimal(string: "0.0001")!) == .more)
    }

    @Test func aDifferenceThatShowsAsZeroIsTheSame() {
        #expect(ChangeDirection(difference: Decimal(string: "0.004")!, currency: .eur) == .same)
        #expect(ChangeDirection(difference: Decimal(string: "-0.004")!, currency: .eur) == .same)
        // Half a cent rounds away from zero, so it shows as €0.01.
        #expect(ChangeDirection(difference: Decimal(string: "0.005")!, currency: .eur) == .more)
        #expect(ChangeDirection(difference: Decimal(string: "-0.005")!, currency: .eur) == .less)
        // Yen has no minor unit.
        #expect(ChangeDirection(difference: Decimal(string: "0.4")!, currency: .jpy) == .same)
        #expect(ChangeDirection(difference: 1, currency: .jpy) == .more)
    }

    /// For every difference in minor units, the shown direction follows the sign of the rounded value.
    @Test func theShownDirectionMatchesAnIntegerReference() async {
        await propertyCheck(count: 500, input: Gen.int(in: -20_000...20_000), Gen.int(in: 0...1)) { thousandths, currencyIndex in
            let currency: CurrencyCode = currencyIndex == 0 ? .eur : .jpy
            let digits = CurrencyMetadata.fractionDigits(for: currency)
            // A value with three more places than the currency shows, so rounding matters.
            let value = Decimal(sign: thousandths < 0 ? .minus : .plus, exponent: -(digits + 3),
                                significand: Decimal(abs(thousandths)))
            // Reference: round half away from zero in integers, at 1000 sub-units per shown unit.
            let shownUnits = (abs(thousandths) + 500) / 1000 * (thousandths < 0 ? -1 : 1)
            let expected: ChangeDirection = shownUnits > 0 ? .more : shownUnits < 0 ? .less : .same
            #expect(ChangeDirection(difference: value, currency: currency) == expected)
        }
    }
}
