import ExpenseCore
import Foundation
import Observation

/// Adds a category or edits one's name, symbol and color. The name is checked with
/// `CategoryNameValidator` while typing, and the repository checks it again when saving.
@MainActor
@Observable
final class CategoryFormModel {
    enum Mode: Equatable {
        case add
        case edit(CategorySnapshot)
    }

    let mode: Mode
    var name: String
    var symbolName: String
    var colorToken: String
    private(set) var isSaving = false
    /// Why the last save failed, when the problem is not one the name field already shows.
    private(set) var saveIssue: CategoryIssue?

    @ObservationIgnored private let store: any CategoryManaging
    /// Every category, for the duplicate-name check.
    private var existing: [CategorySnapshot] = []

    init(store: any CategoryManaging, mode: Mode) {
        self.store = store
        self.mode = mode
        switch mode {
        case .add:
            name = ""
            symbolName = CategoryPalette.defaultSymbolName
            colorToken = CategoryPalette.defaultColorToken
        case .edit(let category):
            name = category.name
            symbolName = category.symbolName
            colorToken = category.colorToken
        }
    }

    func load() async {
        existing = (try? await store.categories()) ?? []
    }

    var editedCategory: CategorySnapshot? {
        if case .edit(let category) = mode { return category }
        return nil
    }

    /// The trimmed name, or the reason it is not acceptable.
    private var validation: Result<String, CategoryNameError> {
        CategoryNameValidator.validate(name, among: existing, excluding: editedCategory?.id)
    }

    /// The text to show under the name field. A new form stays quiet until the user types.
    var message: String? {
        if name != (editedCategory?.name ?? ""), case .failure(let error) = validation {
            return CategoryIssue(error).message
        }
        return saveIssue?.message
    }

    var hasChanges: Bool {
        guard let original = editedCategory else { return true }
        return name != original.name || symbolName != original.symbolName || colorToken != original.colorToken
    }

    var canSave: Bool {
        guard case .success = validation else { return false }
        return hasChanges && !isSaving
    }

    /// Saves the change. Returns true when it is stored; false leaves the form open with a message.
    func save() async -> Bool {
        guard canSave, case .success(let trimmed) = validation else { return false }
        isSaving = true
        saveIssue = nil
        defer { isSaving = false }
        do {
            switch mode {
            case .add:
                try await store.addCategory(name: trimmed, symbolName: symbolName, colorToken: colorToken, at: Date())
            case .edit(let original):
                if trimmed != original.name {
                    try await store.renameCategory(id: original.id, to: trimmed, at: Date())
                }
                if symbolName != original.symbolName || colorToken != original.colorToken {
                    try await store.restyleCategory(id: original.id, symbolName: symbolName, colorToken: colorToken, at: Date())
                }
            }
            return true
        } catch {
            saveIssue = CategoryIssue(error)
            return false
        }
    }
}
