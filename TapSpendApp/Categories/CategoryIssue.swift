import ExpenseCore
import Foundation

/// Why a category or quick-set change was refused or failed, in terms the screens can show.
/// The rules themselves live in `ExpenseCore`; this only translates their errors.
enum CategoryIssue: Error, Equatable {
    case nameEmpty
    case nameTooLong(maximum: Int)
    case nameDuplicate
    /// Archiving would leave the default quick set empty (requirement 3.6).
    case cannotArchiveOnlyDefaultCategory
    /// A quick set already holds the most categories it may (requirements 3.2 and 4.4).
    case quickSetFull
    /// A quick set may not be left empty (requirement 3.3).
    case quickSetNeedsOne
    /// Restoring would give two active categories the same name (requirement 2.4).
    case restoreNameTaken
    case notFound
    case storageFailed

    init(_ error: any Error) {
        switch error {
        case let error as CategoryNameError: self.init(error)
        case RepositoryError.category(.invalidName(let error)): self.init(error)
        case RepositoryError.category(.unknownCategory), RepositoryError.notFound: self = .notFound
        case RepositoryError.quickSet(.cannotArchiveOnlyDefaultCategory): self = .cannotArchiveOnlyDefaultCategory
        case RepositoryError.quickSet(.atMostSeven): self = .quickSetFull
        case RepositoryError.quickSet(.atLeastOneRequired): self = .quickSetNeedsOne
        case RepositoryError.quickSet(.categoryNotActive): self = .notFound
        default: self = .storageFailed
        }
    }

    init(_ error: CategoryNameError) {
        switch error {
        case .empty: self = .nameEmpty
        case .tooLong(let maximum): self = .nameTooLong(maximum: maximum)
        case .duplicate: self = .nameDuplicate
        }
    }

    /// The same problem met while restoring, where a duplicate name needs a different explanation.
    var whenRestoring: CategoryIssue { self == .nameDuplicate ? .restoreNameTaken : self }

    /// The localized text to show.
    var message: String {
        switch self {
        case .nameEmpty: String(localized: "category.issue.nameEmpty")
        case .nameTooLong(let maximum): String(format: String(localized: "category.issue.nameTooLong.format"), maximum)
        case .nameDuplicate: String(localized: "category.issue.nameDuplicate")
        case .cannotArchiveOnlyDefaultCategory: String(localized: "category.issue.cannotArchiveOnlyDefault")
        case .quickSetFull: String(localized: "category.issue.quickSetFull")
        case .quickSetNeedsOne: String(localized: "category.issue.quickSetNeedsOne")
        case .restoreNameTaken: String(localized: "category.issue.restoreNameTaken")
        case .notFound: String(localized: "category.issue.notFound")
        case .storageFailed: String(localized: "category.issue.storageFailed")
        }
    }
}
