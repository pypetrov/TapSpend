import ExpenseCore
import Foundation
import Observation

/// Loads the categories, tracks the user's choice for the default quick set and saves it
/// (requirements 1.3 and 3.1). Changes go through the repository's quick-set commands, so the
/// 1-to-7 rule is enforced in one place.
@MainActor
@Observable
final class QuickCategoriesModel {
    enum Phase: Equatable {
        case loading
        case ready
        case loadFailed
        case saving
        case saveFailed
    }

    private(set) var phase: Phase = .loading
    /// Active categories, in catalog order.
    private(set) var categories: [CategorySnapshot] = []
    /// Starts as the stored default set: the suggested five on a new install, and whatever the
    /// user already has on an existing one.
    private(set) var selection = QuickSetSelection([])

    @ObservationIgnored private let store: any QuickSetStoring
    @ObservationIgnored private var storedIDs: [UUID] = []

    init(store: any QuickSetStoring) {
        self.store = store
    }

    /// Whether the choice can be changed right now.
    var isEditable: Bool { phase == .ready || phase == .saveFailed }

    var canContinue: Bool { isEditable && selection.canSave }

    func load() async {
        phase = .loading
        do {
            categories = try await store.categories().filter { !$0.isArchived }
            storedIDs = try await store.quickSets().defaultCategoryIDs
            selection = QuickSetSelection(storedIDs)
            phase = .ready
        } catch {
            phase = .loadFailed
        }
    }

    func toggle(_ id: UUID) {
        guard isEditable else { return }
        selection.toggle(id)
    }

    /// Saves the choice. Returns true when the stored default set now equals the selection.
    func save() async -> Bool {
        guard canContinue else { return false }
        phase = .saving
        do {
            for command in selection.commands(from: storedIDs) {
                try await store.applyQuickSet(command, at: Date())
            }
            storedIDs = selection.ids
            phase = .ready
            return true
        } catch {
            // Some commands may have been applied; read the real state so a retry starts from it.
            storedIDs = (try? await store.quickSets().defaultCategoryIDs) ?? storedIDs
            phase = .saveFailed
            return false
        }
    }
}
