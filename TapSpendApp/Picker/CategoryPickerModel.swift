import ExpenseCore
import Foundation
import Observation

/// The category picker for one captured payment. It only reads until `choose(_:)` is called: loading,
/// reloading and every projection leave the payment untouched (requirement 10.9).
///
/// Closing the picker and haptics belong to `PickerCompletion`, which reacts to the results of `choose`
/// and `discard`; Skip only closes the picker, so it is not a command here, and Undo belongs to the app (`UndoCenter`). The user may also supply a missing amount
/// (`setAmount`) or card (`selectCard`); neither files the payment.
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

    /// How `setAmount` or `selectCard` ended.
    enum EditResult: Equatable {
        case saved
        /// The typed amount cannot be saved. Only `setAmount` returns this; nothing was written.
        case invalidAmount(AmountEntry.Issue)
        case expenseMissing
        case failed
        /// Another save is still running, or the picker is not showing a payment.
        case ignored
    }
    /// How `discard` ended.
    enum DiscardResult: Equatable {
        /// The payment is deleted. The snapshot is what Undo restores (requirements 10.12 to 10.14).
        case discarded(ExpenseSnapshot)
        case expenseMissing
        case failed
        /// Another save is still running, or the picker is not showing a payment.
        case ignored
    }
    let expenseID: UUID
    private(set) var state: State = .loading
    private(set) var isSaving = false

    @ObservationIgnored private let store: any CategoryPickerStoring
    @ObservationIgnored private let now: @Sendable () -> Date
    @ObservationIgnored private let formatter: MoneyFormatter
    /// The currency an entered amount gets when the text names none.
    @ObservationIgnored private let defaultCurrency: CurrencyCode

    init(
        expenseID: UUID,
        store: any CategoryPickerStoring,
        now: @escaping @Sendable () -> Date = { Date() },
        formatter: MoneyFormatter = MoneyFormatter(),
        defaultCurrency: CurrencyCode = .eur
    ) {
        self.expenseID = expenseID
        self.store = store
        self.now = now
        self.formatter = formatter
        self.defaultCurrency = defaultCurrency
    }

    /// The loaded content, if the payment is showing.
    var content: CategoryPickerContent? {
        if case .ready(let content) = state { return content }
        return nil
    }

    /// Loads the picker, then keeps it current until the calling task is cancelled.
    func observe() async {
        await observeStoreChanges(subscribe: { store.changes() }, reload: { await reload() })
    }

    func retry() async {
        state = .loading
        await reload()
    }

    /// Files the payment under `categoryID`. The only way the picker changes a category (requirement 10.9).
    func choose(_ categoryID: UUID) async -> ChooseResult {
        guard let content, !isSaving else { return .ignored }
        let activeIDs = Set(content.moreCategories.map(\.id))
        let before = PickerState(cardID: content.expense.cardID, money: content.expense.money)
        let after = PickerReducer.reduce(before, .choose(categoryID), activeCategoryIDs: activeIDs)
        guard after.categoryID == categoryID else {
            return content.needsAmount ? .needsAmount : .categoryUnavailable
        }

        isSaving = true
        defer { isSaving = false }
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

    /// Saves the amount the user typed for a payment that has none (requirement 10.15). The payment
    /// stays pending; choosing a category is a separate, explicit step.
    func setAmount(_ text: String) async -> EditResult {
        guard content != nil, !isSaving else { return .ignored }
        switch AmountEntry.parse(text, defaultCurrency: defaultCurrency) {
        case .failure(let issue): return .invalidAmount(issue)
        case .success(let money): return await save(.amount(money))
        }
    }
    /// Links the payment to a registered card (requirement 10.3).
    func selectCard(_ cardID: UUID) async -> EditResult {
        guard content != nil, !isSaving else { return .ignored }
        return await save(.card(cardID))
    }
    /// Deletes the payment, only when the user has confirmed (requirement 10.12). Undo is offered by the
    /// caller from the returned snapshot.
    func discard() async -> DiscardResult {
        guard content != nil, !isSaving else { return .ignored }
        isSaving = true
        defer { isSaving = false }
        do {
            return .discarded(try await store.discard(id: expenseID))
        } catch RepositoryError.notFound {
            state = .expenseMissing
            return .expenseMissing
        } catch {
            return .failed
        }
    }
    private func save(_ edit: PendingPaymentEdit) async -> EditResult {
        isSaving = true
        defer { isSaving = false }
        do {
            try await store.apply(edit, to: expenseID, at: now())
            await reload()
            return .saved
        } catch RepositoryError.notFound {
            // The payment or, for a card edit, the card is gone; a reload tells which.
            await reload()
            return state == .expenseMissing ? .expenseMissing : .failed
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
