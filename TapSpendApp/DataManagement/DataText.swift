import ExpenseCore
import Foundation

/// Wording of the Data management page that is built from counts. All text lives in
/// `Localizable.xcstrings` (requirement 17.6).
enum DataText {
    static let catalogKeys = [
        "data.delete.title %lld", "data.period.count %lld", "data.result.deleted %lld", "data.cards %lld",
        "data.reset.confirm.message %@ %@", "card.delete.message %@", "data.restore.confirm.message %@ %@ %@ %@",
        "data.backup.last %@",
    ] + issueKeys + [
        "data.section.backup", "data.backup.create", "data.backup.restore", "data.backup.export", "data.backup.never",
        "data.backup.footer", "data.backup.saved", "data.backup.failed", "data.export.saved", "data.export.failed",
        "data.restore.confirm.title", "data.restore.confirm", "data.restore.done", "data.restore.failed",
    ]
    private static let issueKeys = [
        "data.restore.issue.unreadable", "data.restore.issue.newer", "data.restore.issue.duplicateID",
        "data.restore.issue.amount", "data.restore.issue.category", "data.restore.issue.card",
        "data.restore.issue.cardAlias", "data.restore.issue.builtIn", "data.restore.issue.alias",
        "data.restore.issue.quickSet",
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
    /// The restore confirmation: what is on this iPhone now, and what the file holds (36.7).
    static func restoreMessage(currentPayments: Int, currentCards: Int, filePayments: Int, fileCards: Int) -> String {
        String(localized: "data.restore.confirm.message \(CardText.payments(currentPayments)) \(cards(currentCards)) \(CardText.payments(filePayments)) \(cards(fileCards))")
    }
    /// "Last backup: 29 Dec 2026 at 14:05".
    static func lastBackup(_ date: Date) -> String {
        String(localized: "data.backup.last \(date.formatted(date: .abbreviated, time: .shortened))")
    }
    /// What is wrong with a picked file, in words (36.5, 36.6). Record identifiers are not shown.
    static func restoreIssue(_ issue: BackupIssue) -> String {
        switch issue {
        case .unreadable: String(localized: "data.restore.issue.unreadable")
        case .newerVersion: String(localized: "data.restore.issue.newer")
        case .duplicateID: String(localized: "data.restore.issue.duplicateID")
        case .invalidAmount: String(localized: "data.restore.issue.amount")
        case .missingCategory: String(localized: "data.restore.issue.category")
        case .missingCard: String(localized: "data.restore.issue.card")
        case .cardWithoutAlias: String(localized: "data.restore.issue.cardAlias")
        case .missingBuiltIn: String(localized: "data.restore.issue.builtIn")
        case .duplicateAlias: String(localized: "data.restore.issue.alias")
        case .invalidQuickSet: String(localized: "data.restore.issue.quickSet")
        }
    }
}
