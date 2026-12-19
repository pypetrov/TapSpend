import Foundation
/// Localized wording of the pending views. All text lives in `Localizable.xcstrings` (requirement 17.6).
enum PendingText {
    /// "4 payments need a category", with the singular form for one payment.
    static func banner(count: Int) -> String {
        String(localized: "pending.banner \(count)")
    }
    /// The plain catalog keys the pending views read, for the catalog-completeness test. The banner
    /// has plural forms and is checked through `banner(count:)`.
    static let catalogKeys = ["pending.inbox.title", "pending.inbox.empty.title", "pending.inbox.empty.description"]
}
