import Foundation
import PropertyBased
import Testing
@testable import ExpenseCore

/// Feature: apple-pay-expense-tracker, Property 9: No implicit category assignment.
/// Validates: Requirements 10.9.
@Suite("Property 9: no implicit category assignment")
struct PickerPropertyTests {
    private static let categories: [UUID] = (0..<5).map { _ in UUID() }
    private static let cards: [UUID] = (0..<3).map { _ in UUID() }

    private static func action(kind: Int, index: Int) -> PickerAction {
        switch kind {
        case 0: return .showAllCategories
        case 1: return .hideAllCategories
        case 2: return .skip
        case 3: return .discard
        case 4: return .undoDiscard
        case 5: return .selectCard(cards[index % cards.count])
        default: return .setAmount(Money(amount: Decimal(index + 1), currency: .eur))
        }
    }

    /// Every action except `.choose`.
    static let actions = zip(Gen.int(in: 0...6), Gen.int(in: 0...9)).array(of: 0...25)

    @Test func nothingButAnExplicitChooseEverSetsACategory() async {
        let active = Set(Self.categories)
        await propertyCheck(count: 500, input: Self.actions, Gen.bool) { generated, startsWithAmount in
            var state = PickerState(money: startsWithAmount ? Money(amount: 5, currency: .eur) : nil)
            for (kind, index) in generated {
                state = PickerReducer.reduce(state, Self.action(kind: kind, index: index), activeCategoryIDs: active)
                #expect(state.categoryID == nil)
            }
        }
    }

    @Test func aChooseOnAnOpenPaymentWithAnAmountDoesAssign() async {
        // Guards against the property above passing only because choose never works.
        let active = Set(Self.categories)
        await propertyCheck(count: 200, input: Self.actions, Gen.int(in: 0...4)) { generated, pick in
            var state = PickerState(money: Money(amount: 5, currency: .eur))
            for (kind, index) in generated where kind != 2 && kind != 3 {          // skip and discard would close it
                state = PickerReducer.reduce(state, Self.action(kind: kind, index: index), activeCategoryIDs: active)
            }
            state = PickerReducer.reduce(state, .choose(Self.categories[pick]), activeCategoryIDs: active)
            #expect(state.categoryID == Self.categories[pick])
        }
    }
}
