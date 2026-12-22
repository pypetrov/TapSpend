import ExpenseCore
import Foundation

/// Why a card change was refused or failed, in terms the screens can show.
/// The rules themselves live in `ExpenseCore` (`CardRegistry`); this only translates their errors.
enum CardIssue: Error, Equatable {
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
        // The merge screen lists only other cards, so `.sameCard` is not expected; it reads as a missing card.
        case .unknownCard, .sameCard: self = .notFound
        }
    }

    /// The localized text to show.
    var message: String {
        switch self {
        case .displayNameEmpty: String(localized: "card.issue.displayNameEmpty")
        case .notFound: String(localized: "card.issue.notFound")
        case .storageFailed: String(localized: "card.issue.storageFailed")
        }
    }
}
