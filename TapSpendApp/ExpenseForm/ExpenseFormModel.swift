import ExpenseCore
import Foundation
import Observation
/// The manual expense form (requirement 12): adds an expense, or edits or deletes a stored one.
///
/// Everything the user can change is in `fields`. The model checks them (an amount greater than zero
/// in the chosen currency, and an active category), builds the `ExpenseDraft` and maps the
/// repository's errors to messages. The category and card lists follow the store while the form is open.
@MainActor
@Observable
final class ExpenseFormModel {
    enum Mode: Equatable, Sendable {
        case add
        /// Edits the stored expense with this id; `load()` reads its values into the form.
        case edit(UUID)
    }
    enum Phase: Equatable {
        case loading
        case ready
        /// The expense being edited no longer exists.
        case notFound
        case loadFailed
    }
    /// Every value the user can change. Compared with the values the form opened with to find unsaved changes.
    struct Fields: Equatable {
        var amountText = ""
        var currency: CurrencyCode
        var categoryID: UUID?
        var paymentDate: Date
        var cardID: UUID?
        var merchant = ""
        var note = ""
    }
    let mode: Mode
    var fields: Fields
    private(set) var phase: Phase
    private(set) var categories: [CategorySnapshot] = []
    private(set) var cards: [CardSnapshot] = []
    private(set) var isSaving = false
    /// Why the last save or delete failed. Cleared by the next attempt; `saveMessage` hides it once the user edits a field.
    private(set) var saveIssue: ExpenseFormIssue?
    @ObservationIgnored private let store: any ExpenseFormStoring
    @ObservationIgnored private let now: @Sendable () -> Date
    @ObservationIgnored private let locale: Locale
    /// The values the form opened with, to compare against.
    private var initial: Fields
    /// The fields as they were when the last save or delete failed.
    private var fieldsAtFailure: Fields?
    /// The category the stored expense already has; it stays choosable even if it was archived since.
    private var originalCategoryID: UUID?
    /// `defaultCurrency` and `now` fill a new expense (requirements 12.2 and 17.2); an edited expense keeps its own.
    init(
        store: any ExpenseFormStoring, mode: Mode, defaultCurrency: CurrencyCode,
        now: @escaping @Sendable () -> Date = { Date() }, locale: Locale = .current
    ) {
        self.store = store
        self.mode = mode
        self.now = now
        self.locale = locale
        let blank = Fields(currency: defaultCurrency, paymentDate: now())
        fields = blank
        initial = blank
        phase = mode == .add ? .ready : .loading
    }
    var editedID: UUID? {
        if case .edit(let id) = mode { return id }
        return nil
    }
    // MARK: - Loading
    /// Loads the lists (and the expense, when editing), then keeps the lists current until the calling task is cancelled.
    func observe() async {
        await observeStoreChanges(subscribe: { store.changes() }, reload: { await reload() })
    }
    func retry() async {
        phase = .loading
        await reload()
    }
    private func reload() async {
        do {
            categories = try await store.categories()
            cards = try await store.cards()
            if phase == .loading { try await loadEditedExpense() }
        } catch {
            // A failed refresh keeps what is shown; only the first load has nothing to keep.
            if phase == .loading { phase = .loadFailed }
        }
    }
    private func loadEditedExpense() async throws {
        guard let id = editedID else { phase = .ready; return }
        guard let expense = try await store.expense(id: id) else { phase = .notFound; return }
        var loaded = Fields(currency: expense.money?.currency ?? initial.currency, paymentDate: expense.paymentDate)
        loaded.amountText = expense.money.map { AmountEntry.editableText(for: $0, locale: locale) } ?? ""
        loaded.categoryID = expense.categoryID
        loaded.cardID = expense.cardID
        loaded.merchant = expense.merchant ?? ""
        loaded.note = expense.note ?? ""
        originalCategoryID = expense.categoryID
        initial = loaded
        fields = loaded
        phase = .ready
    }
    // MARK: - What the form offers
    /// Active categories by name. An archived category already on the edited expense is kept, so the
    /// expense still shows it; no other archived category is offered (requirement 12.4).
    var selectableCategories: [CategorySnapshot] {
        categories
            .filter { $0.isActive || $0.id == originalCategoryID }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
    /// The currencies Settings offers, plus the expense's own when it is another one.
    var currencyOptions: [CurrencyCode] {
        let offered = CurrencyMetadata.selectableInSettings
        return offered.contains(fields.currency) ? offered : [fields.currency] + offered
    }
    // MARK: - Checks
    /// The typed amount in the chosen currency, or why it is not acceptable (requirement 12.3).
    var amountCheck: Result<Money, ExpenseFormIssue> {
        switch AmountEntry.parse(fields.amountText, defaultCurrency: fields.currency) {
        case .failure(let issue): return .failure(.amount(issue))
        case .success(let money) where money.currency != fields.currency: return .failure(.amountCurrencyMismatch)
        case .success(let money): return .success(money)
        }
    }
    /// The chosen category, or why there is none (requirement 12.4). An archived category is acceptable only
    /// when the stored expense already had it.
    var categoryCheck: Result<UUID, ExpenseFormIssue> {
        guard let id = fields.categoryID else { return .failure(.categoryRequired) }
        guard id == originalCategoryID || categories.contains(where: { $0.id == id && $0.isActive }) else {
            return .failure(.categoryNotActive)
        }
        return .success(id)
    }
    /// The first reason the form cannot be saved, or nil when it can.
    var blockingIssue: ExpenseFormIssue? {
        if case .failure(let issue) = amountCheck { return issue }
        if case .failure(let issue) = categoryCheck { return issue }
        return nil
    }
    /// Why the typed amount is not acceptable. An empty amount stays quiet until something is typed.
    var amountMessage: String? {
        guard !fields.amountText.isEmpty, case .failure(let issue) = amountCheck else { return nil }
        return issue.message
    }
    /// Why the category is not acceptable. A form with no valid amount yet stays quiet about it, so the
    /// messages come one at a time; a chosen category that cannot be used is always explained.
    var categoryMessage: String? {
        guard case .failure(let issue) = categoryCheck else { return nil }
        guard fields.categoryID != nil || blockingIssueIsOnlyCategory else { return nil }
        return issue.message
    }
    /// Why the last save or delete failed, until the user changes a field.
    var saveMessage: String? {
        guard let saveIssue, fieldsAtFailure == fields else { return nil }
        return saveIssue.message
    }
    private var blockingIssueIsOnlyCategory: Bool {
        if case .success = amountCheck { return true }
        return false
    }
    /// The typed amount as it will be shown, in the device's formatting; nil until it is a valid amount.
    var amountPreview: String? {
        guard case .success(let money) = amountCheck else { return nil }
        return MoneyFormatter(locale: locale).string(for: money)
    }
    var hasUnsavedChanges: Bool { fields != initial }
    var canSave: Bool { phase == .ready && blockingIssue == nil && !isSaving }
    // MARK: - Commands
    /// Saves a new expense or the changes to an edited one. Returns true when it is stored; false leaves
    /// the form open with a message saying why (requirements 12.1, 12.3, 12.4 and 12.5).
    func save() async -> Bool {
        guard phase == .ready, !isSaving else { return false }
        isSaving = true
        saveIssue = nil
        defer { isSaving = false }
        do {
            let draft = try makeDraft()
            if editedID == nil {
                _ = try await store.saveManual(draft, at: now())
            } else {
                _ = try await store.update(draft, at: now())
            }
            initial = fields
            return true
        } catch {
            fail(error as? ExpenseFormIssue ?? ExpenseFormIssue(error))
            return false
        }
    }
    /// Deletes the edited expense (requirement 12.6). An expense that is already gone counts as deleted.
    func delete() async -> Bool {
        guard let id = editedID, phase == .ready, !isSaving else { return false }
        isSaving = true
        saveIssue = nil
        defer { isSaving = false }
        do {
            try await store.delete(id: id)
            return true
        } catch RepositoryError.notFound {
            return true
        } catch {
            fail(ExpenseFormIssue(error))
            return false
        }
    }
    private func fail(_ issue: ExpenseFormIssue) {
        saveIssue = issue
        fieldsAtFailure = fields
    }
    private func makeDraft() throws -> ExpenseDraft {
        let money = try amountCheck.get()
        let categoryID = try categoryCheck.get()
        return ExpenseDraft(
            id: editedID, money: money, merchant: fields.merchant, cardID: fields.cardID,
            categoryID: categoryID, paymentDate: fields.paymentDate, note: fields.note
        )
    }
}
