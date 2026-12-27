import ExpenseCore
import Foundation

/// The categories a pending payment's notification offers as buttons (requirement 35.2).
protocol NotificationActionSource: Sendable {
    /// In button order. Empty when only Choose is offered, including when the store cannot be read.
    func categoryActions(for expense: ExpenseSnapshot) async -> [CategorySnapshot]
}

/// Reads the categories, quick sets and history as the picker does, and applies `CategoryActionPlanner`, so the
/// buttons follow the same suggestion and quick-set rules as the picker's tiles.
struct StoreNotificationActionSource: NotificationActionSource {
    let expenses: any ExpenseRepository
    let catalog: any QuickSetStoring

    func categoryActions(for expense: ExpenseSnapshot) async -> [CategorySnapshot] {
        do {
            let active = try await catalog.categories().filter(\.isActive)
            let byID = Dictionary(uniqueKeysWithValues: active.map { ($0.id, $0) })
            let quickSet = QuickSetPolicy().categories(for: expense.cardID, in: try await catalog.quickSets())
            var suggestion: UUID?
            if let merchant = expense.merchant {
                suggestion = CategorySuggester().suggestion(
                    merchant: merchant, history: try await expenses.query(ExpenseQuery()), activeCategoryIDs: Set(byID.keys))
            }
            return CategoryActionPlanner()
                .actions(for: expense, suggestion: suggestion, quickSet: quickSet, activeCategoryIDs: Set(byID.keys))
                .compactMap { byID[$0] }
        } catch {
            return []
        }
    }
}

/// Posts through the open store's notification client, which knows the categories for the buttons. The capture
/// intent is built before the store opens, so it looks the client up when it posts.
struct SessionFallbackNotifier: FallbackNotifying {
    let session: AppSession
    /// Used if the store's dependencies are gone; its notifications offer only Choose.
    let fallback: NotificationClient

    func postPendingPaymentNotification(for expense: ExpenseSnapshot, presentation: CapturePresentation) async throws {
        let client = await MainActor.run { session.bootstrapper.dependencies?.notifications } ?? fallback
        try await client.postPendingPaymentNotification(for: expense, presentation: presentation)
    }
}
