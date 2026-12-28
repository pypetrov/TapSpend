import ExpenseCore
import Foundation

extension InsightsPresenter {
    /// A comparison as a Change_Badge's direction and words (37.6). `more` and `less` receive the size of the
    /// difference; a difference that shows as zero in `currency` reads as `same`.
    static func change(_ difference: Decimal, in currency: CurrencyCode, more: (Decimal) -> String,
                       less: (Decimal) -> String, same: () -> String) -> ChangeText {
        let direction = ChangeDirection(difference: difference, currency: currency)
        let text = switch direction {
        case .more: more(difference)
        case .less: less(-difference)
        case .same: same()
        }
        return ChangeText(direction: direction, text: text)
    }
}
