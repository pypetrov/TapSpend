import ExpenseCore
import Foundation
import Observation

/// The category picker for one captured payment. It only reads until `choose(_:)` is called: loading,
/// reloading and every projection leave the payment untouched (requirement 10.9).
///
/// Closing the picker and haptics belong to the screen that reacts to `choose`'s result; Skip,
/// Discard and Undo are further commands on this model.
@MainActor
@Observable
final class CategoryPickerModel {
    enum State: Equatable {
        case loading
        case ready(CategoryPickerContent)
        /// The payment was deleted or never existed (requirement 9.5).
        case expenseMissing
        case failed
    }

    /// How a `choose` call ended, for the screen to act on.
    enum ChooseResult: Equatable {
        case assigned
        /// The payment has no amount yet (requirement 10.15).
        case needsAmount
        /// The category is archived or unknown, so it cannot be newly chosen.
        case categoryUnavailable
        case expenseMissing
        case failed
        /// Another choice is still being saved, or the picker is not showing a payment.
        case ignored
    }

    let expenseID: UUID
    private(set) var state: State = .loading
    private(set) var isAssigning = false

    @ObservationIgnored private let store: any CategoryPickerStoring
    @ObservationIgnored private let now: @Sendable () -> Date
    @ObservationIgnored private let formatter: MoneyFormatter

    init(
        expenseID: UUID,
        store: any CategoryPickerStoring,
        now: @escaping @Sendable () -> Date = { Date() },
        formatter: MoneyFormatter = MoneyFormatter()
    ) {
        self.expenseID = expenseID
        self.store = store
        self.now = now
        self.formatter = formatter
    }

    /// The loaded content, if the payment is showing.
    var content: CategoryPickerContent? {
        if case .ready(let content) = state { return content }
        return nil
    }

    /// Loads the picker, then keeps it current until the calling task is cancelled.
    func observe() async {
        // Subscribe first, so a change that lands during the first load is not missed.
        let changes = store.changes()
        await reload()
        for await _ in changes { await reload() }
    }

    func retry() async {
        state = .loading
        await reload()
    }

    /// Files the payment under `categoryID`. The only way the picker changes a category (requirement 10.9).
    func choose(_ categoryID: UUID) async -> ChooseResult {
        guard let content, !isAssigning else { return .ignored }
        let activeIDs = Set(content.moreCategories.map(\.id))
        let before = PickerState(cardID: content.expense.cardID, money: content.expense.money)
        let after = PickerReducer.reduce(before, .choose(categoryID), activeCategoryIDs: activeIDs)
        guard after.categoryID == categoryID else {
            return content.needsAmount ? .needsAmount : .categoryUnavailable
        }

        isAssigning = true
        defer { isAssigning = false }
        do {
            try await store.assign(categoryID: categoryID, to: expenseID, at: now())
            await reload()
            return .assigned
        } catch RepositoryError.notFound {
            state = .expenseMissing
            return .expenseMissing
        } catch RepositoryError.categoryNotActive {
            await reload()
            return .categoryUnavailable
        } catch {
            return .failed
        }
    }

    private func reload() async {
        do {
            guard let expense = try await store.expense(id: expenseID) else {
                state = .expenseMissing
                return
            }
            state = .ready(CategoryPickerContent(
                expense: expense,
                categories: try await store.categories(),
                cards: try await store.cards(),
                quickSets: try await store.quickSets(),
                history: try await store.history(),
                formatter: formatter
            ))
        } catch {
            // A failed refresh keeps what is already shown; only a first load has nothing to keep.
            if state == .loading { state = .failed }
        }
    }
}
