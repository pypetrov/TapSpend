import ExpenseCore
import Foundation
import Observation

/// What a destructive action ended with, for the message shown on the page.
enum DataActionResult: Equatable {
    case deleted(Int)
    case wasReset
    /// Nothing was saved (requirement 25.18).
    case failed

    var message: String {
        switch self {
        case .deleted(let count): DataText.deleted(count)
        case .wasReset: String(localized: "data.result.reset")
        case .failed: String(localized: "data.result.failed")
        }
    }
}

/// The payments that can be selected for deletion, newest first (requirement 25.3). The list follows
/// the store, so a payment captured or deleted elsewhere appears or disappears at once.
@MainActor
@Observable
final class PaymentSelectionModel {
    struct Row: Identifiable, Equatable {
        let id: UUID
        let title: String
        let detail: String
        let date: Date
        let isPending: Bool
    }

    private(set) var rows: [Row] = []
    private(set) var isLoaded = false
    var selection: Set<UUID> = []
    private(set) var result: DataActionResult?
    private(set) var isWorking = false
    @ObservationIgnored private let expenses: any ExpenseRepository
    @ObservationIgnored private let cards: any CardManaging
    @ObservationIgnored private let coordinator: DestructiveActionCoordinator
    @ObservationIgnored private let formatter: MoneyFormatter
    @ObservationIgnored private let onChange: @MainActor () -> Void

    init(expenses: any ExpenseRepository, cards: any CardManaging, coordinator: DestructiveActionCoordinator,
         formatter: MoneyFormatter = MoneyFormatter(), onChange: @escaping @MainActor () -> Void = {}) {
        self.expenses = expenses
        self.cards = cards
        self.coordinator = coordinator
        self.formatter = formatter
        self.onChange = onChange
    }

    func observe() async {
        await observeStoreChanges(subscribe: { cards.changes() }, reload: { await reload() })
    }

    private func reload() async {
        guard let all = try? await expenses.query(ExpenseQuery()), let known = try? await cards.cards() else { return }
        let names = Dictionary(known.map { ($0.id, $0.displayName) }, uniquingKeysWith: { first, _ in first })
        rows = all.map { expense in
            let text = CaptureText(CapturePresentation(
                expense: expense, cardName: expense.cardID.flatMap { names[$0] }, formatter: formatter))
            return Row(id: expense.id, title: text.merchant, detail: "\(text.amount) · \(text.card)",
                       date: expense.paymentDate, isPending: expense.isPending)
        }
        // A payment that disappeared can no longer be selected.
        selection.formIntersection(Set(rows.map(\.id)))
        isLoaded = true
    }

    /// The number the confirmation states.
    var selectedCount: Int { selection.count }

    /// Deletes the selected payments. Returns true when they are gone; false changed nothing.
    @discardableResult
    func deleteSelected() async -> Bool {
        guard !selection.isEmpty, !isWorking else { return false }
        isWorking = true
        defer { isWorking = false }
        do {
            let receipt = try await coordinator.deleteExpenses(ids: selection)
            selection = []
            result = .deleted(receipt.removedExpenseCount)
            onChange()
            return true
        } catch {
            result = .failed
            return false
        }
    }
}

/// Deletes the payments of a period, showing their count first (requirement 25.4). The period is the
/// same half-open interval the Activity list uses.
@MainActor
@Observable
final class PeriodDeletionModel {
    private(set) var count: Int?
    private(set) var result: DataActionResult?
    private(set) var isWorking = false
    @ObservationIgnored private let coordinator: DestructiveActionCoordinator
    @ObservationIgnored private let onChange: @MainActor () -> Void

    init(coordinator: DestructiveActionCoordinator, onChange: @escaping @MainActor () -> Void = {}) {
        self.coordinator = coordinator
        self.onChange = onChange
    }

    /// Counts the payments of `interval`. The count stays nil while it is being read or when it failed.
    func refreshCount(in interval: DateInterval) async {
        count = nil
        count = try? await coordinator.countExpenses(in: interval)
    }

    /// Deletes the payments of `interval`. Returns true when they are gone; false changed nothing.
    @discardableResult
    func delete(in interval: DateInterval) async -> Bool {
        guard !isWorking else { return false }
        isWorking = true
        defer { isWorking = false }
        do {
            let receipt = try await coordinator.deleteExpenses(in: interval)
            result = .deleted(receipt.removedExpenseCount)
            count = 0
            onChange()
            return true
        } catch {
            result = .failed
            return false
        }
    }
}

/// Reset all data, gated by typing the word RESET (requirements 25.8 and 25.12).
@MainActor
@Observable
final class ResetModel {
    /// The word the user must type, exactly.
    static let confirmationWord = "RESET"

    var typedText = ""
    private(set) var paymentCount = 0
    private(set) var cardCount = 0
    private(set) var result: DataActionResult?
    private(set) var isWorking = false
    @ObservationIgnored private let coordinator: DestructiveActionCoordinator
    @ObservationIgnored private let cards: any CardManaging
    @ObservationIgnored private let onChange: @MainActor () -> Void

    init(coordinator: DestructiveActionCoordinator, cards: any CardManaging, onChange: @escaping @MainActor () -> Void = {}) {
        self.coordinator = coordinator
        self.cards = cards
        self.onChange = onChange
    }

    /// True only while the text equals the word. Case matters and nothing is trimmed.
    var canReset: Bool { typedText == Self.confirmationWord && !isWorking }

    /// What the confirmation states: the payments and cards that go.
    var confirmationMessage: String { DataText.resetMessage(payments: paymentCount, cards: cardCount) }

    func loadCounts() async {
        let everything = DateInterval(start: .distantPast, end: .distantFuture)
        paymentCount = (try? await coordinator.countExpenses(in: everything)) ?? 0
        cardCount = (try? await cards.cards().count) ?? 0
    }

    /// Resets all data. Returns true when it is done; false changed nothing.
    @discardableResult
    func reset() async -> Bool {
        guard canReset else { return false }
        isWorking = true
        defer { isWorking = false }
        do {
            try await coordinator.resetAllData()
            typedText = ""
            result = .wasReset
            paymentCount = 0
            cardCount = 0
            onChange()
            return true
        } catch {
            result = .failed
            return false
        }
    }
}
