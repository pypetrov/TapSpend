import ExpenseCore
import Foundation
/// Wording the picker builds in code, plus the list of every catalog key the picker reads. All of
/// the text is in `Localizable.xcstrings` (requirement 17.6).
enum PickerText {
    /// What VoiceOver reads for a tile: the category name, and "suggested" when it is the suggestion.
    static func tileLabel(name: String, isSuggested: Bool) -> String {
        isSuggested ? String(format: String(localized: "picker.tile.label.suggested.format"), name) : name
    }
    /// The identifier suffix of a category: its stable built-in key, or its id for a custom category.
    static func tileKey(for category: CategorySnapshot) -> String {
        category.builtInKey ?? category.id.uuidString
    }
    /// Every catalog key the picker reads, in code or in its views, for the catalog-completeness test.
    static let catalogKeys = [
        "picker.suggested", "picker.tile.label.suggested.format", "picker.more", "picker.more.expanded",
        "picker.more.collapsed", "picker.card.choose", "picker.amount.prompt", "picker.amount.placeholder",
        "picker.amount.save", "picker.amount.walletSent %@", "amount.issue.empty", "amount.issue.notPositive",
        "amount.issue.unreadable", "picker.notice.amountRequired", "picker.notice.categoryUnavailable",
        "picker.notice.saveFailed", "picker.duplicate.title", "picker.duplicate.detail", "picker.loading",
        "picker.missing.title", "picker.missing.detail", "picker.missing.close", "picker.failed.title",
        "picker.failed.detail", "picker.failed.retry", "capture.amount.needsReview", "capture.merchant.unknown",
    ]
}
