import Foundation

/// Wording of the Data management page that is built from counts. All text lives in
/// `Localizable.xcstrings` (requirement 17.6).
enum DataText {
    static let catalogKeys = [
        "data.delete.title %lld", "data.period.count %lld", "data.result.deleted %lld", "data.cards %lld",
        "data.reset.confirm.message %@ %@", "card.delete.message %@",
    ]

    /// The confirmation title of a deletion; it states how many payments go (requirement 25.13).
    static func deleteTitle(_ count: Int) -> String { String(localized: "data.delete.title \(count)") }

    /// The count shown before a period is deleted.
    static func periodCount(_ count: Int) -> String { String(localized: "data.period.count \(count)") }

    /// The message after a deletion.
    static func deleted(_ count: Int) -> String { String(localized: "data.result.deleted \(count)") }

    static func cards(_ count: Int) -> String { String(localized: "data.cards \(count)") }

    /// The confirmation of Reset all data, with what it removes.
    static func resetMessage(payments: Int, cards: Int) -> String {
        String(localized: "data.reset.confirm.message \(CardText.payments(payments)) \(Self.cards(cards))")
    }

    /// The confirmation of a card deletion: its payments stay without a card.
    static func deleteCardMessage(paymentCount: Int) -> String {
        String(localized: "card.delete.message \(CardText.payments(paymentCount))")
    }
}
