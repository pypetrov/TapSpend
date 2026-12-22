import ExpenseCore
import Foundation
import Observation

/// Edits a card's display name and color. Cards are created by payments, and the Wallet names that
/// match payments to a card are shown but never edited here (requirements 8.4 and 24.4).
@MainActor
@Observable
final class CardFormModel {
    let card: CardSnapshot
    var displayName: String
    var colorToken: String
    private(set) var isSaving = false
    /// Why the last save failed, when the problem is not one the field already shows.
    private(set) var saveIssue: CardIssue?
    @ObservationIgnored private let store: any CardManaging

    init(store: any CardManaging, card: CardSnapshot) {
        self.store = store
        self.card = card
        displayName = card.displayName
        colorToken = card.colorToken
    }

    /// Every Wallet name that links payments to this card, the first one being the name that created it.
    var walletNames: [String] { card.aliases.map(\.walletName) }

    /// The trimmed display name, or the reason it is not acceptable.
    private var displayNameCheck: Result<String, CardIssue> {
        let trimmed = TextNormalizer.collapseWhitespace(displayName)
        return trimmed.isEmpty ? .failure(.displayNameEmpty) : .success(trimmed)
    }

    /// The text to show under the name field. The form stays quiet until the name is changed.
    var message: String? {
        if displayName != card.displayName, case .failure(let issue) = displayNameCheck { return issue.message }
        return saveIssue?.message
    }

    var hasChanges: Bool {
        TextNormalizer.collapseWhitespace(displayName) != card.displayName || colorToken != card.colorToken
    }

    var canSave: Bool {
        guard case .success = displayNameCheck else { return false }
        return hasChanges && !isSaving
    }

    /// Saves the change. Returns true when it is stored; false leaves the form open with a message.
    func save() async -> Bool {
        guard canSave, case .success(let display) = displayNameCheck else { return false }
        isSaving = true
        saveIssue = nil
        defer { isSaving = false }
        do {
            if display != card.displayName {
                try await store.renameCard(id: card.id, displayName: display, at: Date())
            }
            if colorToken != card.colorToken {
                try await store.recolorCard(id: card.id, colorToken: colorToken, at: Date())
            }
            return true
        } catch {
            saveIssue = CardIssue(error)
            return false
        }
    }
}
