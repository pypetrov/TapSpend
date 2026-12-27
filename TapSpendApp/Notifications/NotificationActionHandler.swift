import ExpenseCore
import Foundation

/// Files a payment from a category button on its notification, without opening the app (requirements 35.5 to 35.7).
struct NotificationActionHandler: Sendable {
    /// The notifying repository, so filing removes the notification and updates the badge like the picker (27.11).
    let repository: any ExpenseRepository
    let catalog: any QuickSetStoring
    let notifications: NotificationClient
    var now: @Sendable () -> Date = { Date() }
    var log: @Sendable (DiagnosticEvent) -> Void = { AppLog.record($0) }

    /// The longest the system waits for a button's work. Each system call inside is bounded more tightly, and a
    /// late finish is dropped rather than holding the response open.
    static let timeLimit = Duration.seconds(20)

    func handle(categoryID: UUID, expenseID: UUID) async {
        do {
            let expense = try await repository.expense(id: expenseID)
            let categories = try await catalog.categories()
            let active = Set(categories.filter(\.isActive).map(\.id))
            switch CategoryActionPlanner().outcome(for: expense, categoryID: categoryID, activeCategoryIDs: active) {
            case .assign:
                try await repository.assign(categoryID: categoryID, to: expenseID, at: now())
            case .repost:
                // The button's category was archived or deleted: the payment stays pending with today's buttons.
                guard let expense else { return }
                let card = try await catalog.cards().first { $0.id == expense.cardID }
                try await notifications.postPendingPaymentNotification(
                    for: expense, presentation: CapturePresentation(expense: expense, cardName: card?.displayName))
            case .ignore:
                return
            }
        } catch {
            log(.storeSaveFailed(code: (error as NSError).code))
        }
    }
}

extension AppSession {
    /// The handler over the open store, opening it first when a button launched the app. Nil if it cannot open.
    func notificationActionHandler() async -> NotificationActionHandler? {
        await start()
        guard let dependencies = bootstrapper.dependencies, let catalog = dependencies.quickSets,
              let notifications = dependencies.notifications else { return nil }
        return NotificationActionHandler(repository: dependencies.repository, catalog: catalog, notifications: notifications)
    }
}
