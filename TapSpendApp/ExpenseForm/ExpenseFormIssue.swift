import Foundation
/// Why an expense cannot be saved or deleted, in terms the form can show.
/// The amount reasons are `AmountEntry`'s; the rest translate the repository's errors.
enum ExpenseFormIssue: Error, Equatable {
    /// The amount text is empty, not positive or not a number (requirement 12.3).
    case amount(AmountEntry.Issue)
    /// The amount text names a different currency than the one chosen next to it.
    case amountCurrencyMismatch
    /// No category is chosen (requirement 12.4).
    case categoryRequired
    /// The chosen category is archived or no longer exists.
    case categoryNotActive
    /// The expense was deleted elsewhere.
    case notFound
    case storageFailed
    init(_ error: any Error) {
        switch error {
        case RepositoryError.invalidAmount: self = .amount(.notPositive)
        case RepositoryError.categoryRequired: self = .categoryRequired
        case RepositoryError.categoryNotActive: self = .categoryNotActive
        case RepositoryError.notFound: self = .notFound
        default: self = .storageFailed
        }
    }
    /// The localized text to show.
    var message: String {
        switch self {
        case .amount(let issue): issue.message
        case .amountCurrencyMismatch: String(localized: "expense.issue.currencyMismatch")
        case .categoryRequired: String(localized: "expense.issue.categoryRequired")
        case .categoryNotActive: String(localized: "expense.issue.categoryNotActive")
        case .notFound: String(localized: "expense.issue.notFound")
        case .storageFailed: String(localized: "expense.issue.storageFailed")
        }
    }
}
