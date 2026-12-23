import ExpenseCore
import Foundation

/// Posts and removes the pending-payment notification (the "Fallback_Notifier", requirement 9).
struct NotificationClient: FallbackNotifying {
    let center: any NotificationCentering

    /// The client over the real notification center.
    static let live = NotificationClient(center: SystemNotificationCenter())

    /// Asks for permission to show alerts, play sounds and set badges. A failure counts as "no".
    func requestAuthorization() async -> Bool {
        (try? await center.requestAuthorization()) ?? false
    }

    /// Posts one notification for the payment, with the formatted amount, merchant and card
    /// (requirement 9.2). The identifier is derived from the payment, so posting again replaces it.
    /// Does nothing when the user has not allowed notifications: the payment stays in the Pending
    /// Inbox and the badge/banner is the way back to it.
    func postPendingPaymentNotification(for expense: ExpenseSnapshot, presentation: CapturePresentation) async throws {
        guard await center.permission().isAllowed else { return }
        let text = CaptureText(presentation)
        try await center.add(LocalNotificationRequest(
            identifier: PendingNotificationPayload.identifier(for: expense.id),
            title: text.notificationTitle,
            body: text.notificationBody,
            userInfo: PendingNotificationPayload.userInfo(for: expense.id)
        ))
    }

    /// Removes the notifications of several payments removed together (requirement 25.14).
    func removeNotifications(for expenseIDs: Set<UUID>) async {
        guard !expenseIDs.isEmpty else { return }
        let identifiers = expenseIDs.map(PendingNotificationPayload.identifier(for:))
        async let delivered: Void = center.removeDelivered(identifiers: identifiers)
        async let pending: Void = center.removePending(identifiers: identifiers)
        _ = await (delivered, pending)
    }
    /// Identifier prefix of the budget notifications (requirement 31); they are cleared with the data.
    static let budgetIdentifierPrefix = "budget."
    /// Removes every pending-payment and budget notification, delivered or waiting, and nothing
    /// else: the signing-expiry reminder stays (requirement 25.17).
    func removeAllPendingPaymentAndBudgetNotifications() async {
        func isManaged(_ identifier: String) -> Bool {
            identifier.hasPrefix(PendingNotificationPayload.identifierPrefix) || identifier.hasPrefix(Self.budgetIdentifierPrefix)
        }
        async let waiting = center.pendingIdentifiers()
        async let shown = center.deliveredIdentifiers()
        let (waitingIDs, shownIDs) = await (waiting, shown)
        async let delivered: Void = center.removeDelivered(identifiers: shownIDs.filter(isManaged))
        async let pending: Void = center.removePending(identifiers: waitingIDs.filter(isManaged))
        _ = await (delivered, pending)
    }
    /// Removes the delivered and any pending notification for a payment that was categorized,
    /// discarded or deleted (requirement 9.6).
    func removeNotification(for expenseID: UUID) async {
        let identifier = PendingNotificationPayload.identifier(for: expenseID)
        // Together, so a center that does not answer costs one wait, not two.
        async let delivered: Void = center.removeDelivered(identifiers: [identifier])
        async let pending: Void = center.removePending(identifiers: [identifier])
        _ = await (delivered, pending)
    }
}
