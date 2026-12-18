import ExpenseCore
import Foundation
import Observation

/// Registers a card by hand, or edits a registered card's display name and color. The Wallet name
/// is the matching key: it is typed once when adding and is read-only afterwards (requirement 8.4).
/// It is checked with `CardRegistry` while typing, and the repository checks it again when saving.
@MainActor
@Observable
final class CardFormModel {
    enum Mode: Equatable {
        case add
        case edit(CardSnapshot)
    }

    let mode: Mode
    var displayName: String
    var colorToken: String
    private(set) var isSaving = false
    /// Why the last save failed, when the problem is not one the fields already show.
    private(set) var saveIssue: CardIssue?

    @ObservationIgnored private let store: any CardManaging
    private var typedWalletName = ""
    /// Every card, for the duplicate Wallet-name check.
    private var existing: [CardSnapshot] = []

    init(store: any CardManaging, mode: Mode) {
        self.store = store
        self.mode = mode
        switch mode {
        case .add:
            displayName = ""
            colorToken = CategoryPalette.defaultColorToken
        case .edit(let card):
            displayName = card.displayName
            colorToken = card.colorToken
        }
    }

    func load() async {
        existing = (try? await store.cards()) ?? []
    }

    var editedCard: CardSnapshot? {
        if case .edit(let card) = mode { return card }
        return nil
    }

    var isWalletNameEditable: Bool { editedCard == nil }

    /// The Wallet name. Writing to it does nothing once the card exists.
    var walletName: String {
        get { editedCard?.walletName ?? typedWalletName }
        set { if isWalletNameEditable { typedWalletName = newValue } }
    }

    /// The trimmed Wallet name for a new card, or the reason it is not acceptable.
    private var walletNameCheck: Result<String, CardIssue> {
        guard isWalletNameEditable else { return .success(walletName) }
        return CardRegistry(cards: existing)
            .adding(walletName: typedWalletName)
            .map { _ in TextNormalizer.collapseWhitespace(typedWalletName) }
            .mapError { CardIssue($0) }
    }

    /// The trimmed display name, or the reason it is not acceptable. A new card may leave it
    /// empty, and then shows its Wallet name.
    private var displayNameCheck: Result<String, CardIssue> {
        let trimmed = TextNormalizer.collapseWhitespace(displayName)
        if trimmed.isEmpty && !isWalletNameEditable { return .failure(.displayNameEmpty) }
        return .success(trimmed)
    }

    /// The text to show under the name fields. A new form stays quiet until the user types.
    var message: String? {
        if typedWalletName != "", case .failure(let issue) = walletNameCheck { return issue.message }
        if let original = editedCard, displayName != original.displayName,
           case .failure(let issue) = displayNameCheck {
            return issue.message
        }
        return saveIssue?.message
    }

    var hasChanges: Bool {
        guard let original = editedCard else { return true }
        return TextNormalizer.collapseWhitespace(displayName) != original.displayName || colorToken != original.colorToken
    }

    var canSave: Bool {
        guard case .success = walletNameCheck, case .success = displayNameCheck else { return false }
        return hasChanges && !isSaving
    }

    /// Saves the change. Returns true when it is stored; false leaves the form open with a message.
    func save() async -> Bool {
        guard canSave, case .success(let wallet) = walletNameCheck, case .success(let display) = displayNameCheck else {
            return false
        }
        isSaving = true
        saveIssue = nil
        defer { isSaving = false }
        do {
            switch mode {
            case .add:
                try await store.addCard(
                    walletName: wallet, displayName: display.isEmpty ? nil : display, colorToken: colorToken, at: Date()
                )
            case .edit(let original):
                if display != original.displayName {
                    try await store.renameCard(id: original.id, displayName: display, at: Date())
                }
                if colorToken != original.colorToken {
                    try await store.recolorCard(id: original.id, colorToken: colorToken, at: Date())
                }
            }
            return true
        } catch {
            saveIssue = CardIssue(error)
            return false
        }
    }
}
