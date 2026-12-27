import ExpenseCore
import Foundation

/// Posts and removes the pending-payment notification (the "Fallback_Notifier", requirement 9).
struct NotificationClient: FallbackNotifying {
    let center: any NotificationCentering
    /// The categories offered as buttons. Without one a notification offers only Choose.
    var actionSource: (any NotificationActionSource)? = nil
    /// How many notification categories stay registered: a still-shown notification keeps its buttons.
    static let maximumRegisteredCategories = 24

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
    /// It offers up to three category buttons and Choose, from the categories as they are now (35.1, 35.10).
    func postPendingPaymentNotification(for expense: ExpenseSnapshot, presentation: CapturePresentation) async throws {
        guard await center.permission().isAllowed else { return }
        let text = CaptureText(presentation)
        let offered = await actionSource?.categoryActions(for: expense) ?? []
        let category = Self.category(for: offered)
        await register(category)
        try await center.add(LocalNotificationRequest(
            identifier: PendingNotificationPayload.identifier(for: expense.id),
            title: text.notificationTitle,
            body: text.notificationBody,
            userInfo: PendingNotificationPayload.userInfo(for: expense.id),
            categoryIdentifier: category.identifier
        ))
    }

    /// One notification category per list of buttons: a button per category, titled with its name, then Choose.
    static func category(for categories: [CategorySnapshot]) -> NotificationActionCategory {
        NotificationActionCategory(
            identifier: NotificationActionID.category(for: categories.map(\.id)),
            actions: categories.map {
                NotificationActionCategory.Action(identifier: NotificationActionID.assign($0.id), title: $0.name, opensApp: false)
            } + [NotificationActionCategory.Action(
                identifier: NotificationActionID.choose, title: CaptureText.chooseActionTitle, opensApp: true)])
    }

    /// Adds the category to the registered ones, replacing an older one with its identifier, so renamed categories
    /// show their new names. Past the limit, categories that no shown or waiting notification uses go first.
    private func register(_ category: NotificationActionCategory) async {
        let inUse = await center.categoryIdentifiersInUse()
        let others = await center.registeredCategories().filter { $0.identifier != category.identifier }
        let kept = others.filter { inUse.contains($0.identifier) } + others.filter { !inUse.contains($0.identifier) }
        await center.setCategories(Array(([category] + kept).prefix(Self.maximumRegisteredCategories)))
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
