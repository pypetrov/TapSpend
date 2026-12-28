import Foundation

/// Everything a Backup_File holds, as domain values (requirement 36.2). The file's own record shapes are private
/// to `BackupCodec`, so the format stays stable when the domain types change. Version 1 has expenses, categories,
/// cards and quick sets; budgets (17.5) and merchant rules (18.4) raise the version, and older files restore with
/// those kinds empty (36.12).
public struct BackupDocument: Equatable, Sendable {
    public static let currentVersion = 1
    public var formatVersion: Int
    public var createdAt: Date
    public var appVersion: String
    public var categories: [CategorySnapshot]
    /// Each card with every alias.
    public var cards: [CardSnapshot]
    public var quickSets: QuickSetState
    public var expenses: [ExpenseSnapshot]

    public init(formatVersion: Int = BackupDocument.currentVersion, createdAt: Date, appVersion: String,
                categories: [CategorySnapshot], cards: [CardSnapshot], quickSets: QuickSetState,
                expenses: [ExpenseSnapshot]) {
        self.formatVersion = formatVersion
        self.createdAt = createdAt
        self.appVersion = appVersion
        self.categories = categories
        self.cards = cards
        self.quickSets = quickSets
        self.expenses = expenses
    }
}

/// Why a picked file cannot be restored (36.4 to 36.6). Each names what is wrong, so the screen can say it.
public enum BackupIssue: Error, Equatable, Sendable {
    /// Not a TapSpend backup, or a record that cannot be read.
    case unreadable
    /// Made by a newer version of the app than this one (36.6).
    case newerVersion(Int)
    /// Two records with the same identifier.
    case duplicateID(UUID)
    /// An amount that is not canonical decimal text greater than zero, or an amount without a valid currency.
    case invalidAmount(UUID)
    /// A payment or quick set that names a category the file does not have.
    case missingCategory(UUID)
    /// A payment or quick set that names a card the file does not have.
    case missingCard(UUID)
    /// A card with no Wallet name.
    case cardWithoutAlias(UUID)
    /// A built-in category the file does not have, by its key.
    case missingBuiltIn(String)
    /// A Wallet name given to two cards, or twice to one, by its matching key.
    case duplicateAlias(String)
    /// A quick set that breaks the 1 to 7 distinct active categories rule (requirement 3).
    case invalidQuickSet
}
