import ExpenseCore
import Foundation
import Observation

/// Deletes one card after a confirmation that states how many payments lose it (requirements 25.6,
/// 25.7 and 25.13). The payments stay in the history as "Unknown card".
@MainActor
@Observable
final class CardDeletionModel {
    let cardID: UUID
    private(set) var paymentCount = 0
    private(set) var isDeleting = false
    private(set) var issue: CardIssue?
    @ObservationIgnored private let store: any CardManaging
    @ObservationIgnored private let coordinator: DestructiveActionCoordinator
    @ObservationIgnored private let onChange: @MainActor () -> Void

    init(cardID: UUID, store: any CardManaging, coordinator: DestructiveActionCoordinator,
         onChange: @escaping @MainActor () -> Void = {}) {
        self.cardID = cardID
        self.store = store
        self.coordinator = coordinator
        self.onChange = onChange
    }

    func loadCount() async {
        paymentCount = (try? await store.cardPaymentCounts()[cardID]) ?? 0
    }

    /// The question of the confirmation.
    var confirmationMessage: String { DataText.deleteCardMessage(paymentCount: paymentCount) }

    /// Deletes the card. Returns true when it is gone; false changed nothing and sets `issue`.
    func delete() async -> Bool {
        guard !isDeleting else { return false }
        isDeleting = true
        issue = nil
        defer { isDeleting = false }
        do {
            try await coordinator.deleteCard(id: cardID)
            onChange()
            return true
        } catch {
            issue = CardIssue(error)
            return false
        }
    }
}
