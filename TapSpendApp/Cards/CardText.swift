import Foundation

/// Localized wording of the Cards page that is built from values. All text lives in
/// `Localizable.xcstrings` (requirement 17.6).
enum CardText {
    static let catalogKeys = [
        "card.payments %lld", "card.merge.wallet.one %@", "card.merge.wallet.many %lld", "card.merge.message %@ %@ %@",
    ]

    /// "1 payment", "12 payments".
    static func payments(_ count: Int) -> String {
        String(localized: "card.payments \(count)")
    }

    /// A card's Wallet names on one line, for the list row.
    static func walletNamesLine(_ names: [String]) -> String {
        names.joined(separator: ", ")
    }

    /// The row's second line as one spoken value: its Wallet names and payment count.
    static func rowDetail(walletNames: [String], paymentCount: Int) -> String {
        "\(walletNamesLine(walletNames)), \(payments(paymentCount))"
    }

    /// The question that confirms a merge, for example
    /// `Move 12 payments and the Wallet name “Debit Mastercard” to UBB?` (requirement 24.7).
    static func mergeMessage(paymentCount: Int, walletNames: [String], targetName: String) -> String {
        let names: String
        if walletNames.count == 1, let only = walletNames.first {
            names = String(localized: "card.merge.wallet.one \(only)")
        } else {
            names = String(localized: "card.merge.wallet.many \(walletNames.count)")
        }
        return String(localized: "card.merge.message \(payments(paymentCount)) \(names) \(targetName)")
    }
}
