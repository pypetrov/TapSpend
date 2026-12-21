import ExpenseCore
import Foundation

/// Why a card change was refused or failed, in terms the screens can show.
/// The rules themselves live in `ExpenseCore` (`CardRegistry`); this only translates their errors.
enum CardIssue: Error, Equatable {
    case walletNameEmpty
    /// Another card already uses an equivalent Wallet name (requirement 8.7).
    case walletNameDuplicate
    case displayNameEmpty
    case notFound
    case storageFailed

    init(_ error: any Error) {
        switch error {
        case let error as CardRegistryError: self.init(error)
        case RepositoryError.card(let error): self.init(error)
        case RepositoryError.notFound: self = .notFound
        default: self = .storageFailed
        }
    }

    init(_ error: CardRegistryError) {
        switch error {
        case .emptyWalletName: self = .walletNameEmpty
        case .duplicateWalletName: self = .walletNameDuplicate
        // `.sameCard` only arises from merging, which the Cards UI adopts in 13.9.
        case .unknownCard, .sameCard: self = .notFound
        }
    }

    /// The localized text to show.
    var message: String {
        switch self {
        case .walletNameEmpty: String(localized: "card.issue.walletNameEmpty")
        case .walletNameDuplicate: String(localized: "card.issue.walletNameDuplicate")
        case .displayNameEmpty: String(localized: "card.issue.displayNameEmpty")
        case .notFound: String(localized: "card.issue.notFound")
        case .storageFailed: String(localized: "card.issue.storageFailed")
        }
    }
}
