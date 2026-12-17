import ExpenseCore
import Testing
import UIKit
@testable import TapSpend

/// Every value the pickers offer can be drawn and spoken.
@Suite("Category style")
struct CategoryStyleTests {
    @Test func everyPaletteSymbolExistsInTheSystemSymbolSet() {
        for name in CategoryPalette.symbolNames {
            #expect(UIImage(systemName: name) != nil, "\(name) is not an SF Symbol")
        }
    }

    @Test func everyPaletteSymbolAndColorHasALocalizedVoiceOverName() {
        for name in CategoryPalette.symbolNames {
            #expect(CategoryStyle.symbolLabel(for: name) != "category.symbol.\(name)", "\(name) has no label")
        }
        for token in CategoryPalette.colorTokens {
            #expect(CategoryStyle.colorName(for: token) != "category.color.\(token)", "\(token) has no name")
        }
    }

    @Test func everyIssueHasAMessage() {
        let issues: [CategoryIssue] = [
            .nameEmpty, .nameTooLong(maximum: 30), .nameDuplicate, .cannotArchiveOnlyDefaultCategory,
            .restoreNameTaken, .notFound, .storageFailed,
        ]
        for issue in issues {
            #expect(!issue.message.isEmpty && !issue.message.hasPrefix("category.issue."), "\(issue)")
        }
    }

    @Test func repositoryErrorsMapToTheirIssues() {
        #expect(CategoryIssue(RepositoryError.category(.invalidName(.duplicate))) == .nameDuplicate)
        #expect(CategoryIssue(RepositoryError.category(.invalidName(.tooLong(maximum: 30)))) == .nameTooLong(maximum: 30))
        #expect(CategoryIssue(RepositoryError.quickSet(.cannotArchiveOnlyDefaultCategory)) == .cannotArchiveOnlyDefaultCategory)
        #expect(CategoryIssue(RepositoryError.notFound) == .notFound)
        #expect(CategoryIssue(PersistenceError.storeUnavailable("x")) == .storageFailed)
    }
}
