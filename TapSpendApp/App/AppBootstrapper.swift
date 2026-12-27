import Foundation
import Observation

/// What the screens need once the store is open.
struct AppDependencies: Sendable {
    let repository: any ExpenseRepository
    let preferences: AppPreferences
    /// Keeps the Core Data stack alive for as long as the dependencies are.
    let controller: PersistenceController?

    /// Brings the app icon badge in line with the pending count. Nil in tests that do not need it.
    let pendingBadge: PendingBadgeUpdater?

    /// Categories, cards and quick sets, for onboarding and Settings. Nil in tests that do not need them.
    let quickSets: (any QuickSetStoring)?

    /// Category management, for Settings. Nil in tests that do not need it.
    let categories: (any CategoryManaging)?
    /// Card management, for Settings. Nil in tests that do not need it.
    let cards: (any CardManaging)?
    /// Asks for notification permission, for onboarding. Nil in tests that do not need it.
    let notifications: NotificationClient?

    /// Delete and reset commands with their notification and badge clean-up, for Data management and
    /// the Cards page. Nil in tests that do not need them.
    let destructive: DestructiveActionCoordinator?

    /// Opens the Shortcuts app from the Automation Guide. Tests pass a recording opener.
    let shortcuts: ShortcutsLauncher

    init(
        repository: any ExpenseRepository,
        preferences: AppPreferences,
        controller: PersistenceController? = nil,
        pendingBadge: PendingBadgeUpdater? = nil,
        quickSets: (any QuickSetStoring)? = nil,
        categories: (any CategoryManaging)? = nil,
        cards: (any CardManaging)? = nil,
        notifications: NotificationClient? = nil,
        destructive: DestructiveActionCoordinator? = nil,
        shortcuts: ShortcutsLauncher = .system
    ) {
        self.repository = repository
        self.preferences = preferences
        self.controller = controller
        self.pendingBadge = pendingBadge
        self.quickSets = quickSets
        self.categories = categories
        self.cards = cards
        self.notifications = notifications
        self.destructive = destructive
        self.shortcuts = shortcuts
    }

    /// Asks for permission to show alerts, play sounds and set badges. False when the user
    /// declines or when no notification client is available. A UI test can answer for the user (`UITestLaunch`).
    func requestNotificationPermission() async -> Bool {
        if let answer = UITestLaunch.notificationPermission { return answer }
        return await notifications?.requestAuthorization() ?? false
    }

    /// Opens the real store in Application Support. Throws `PersistenceError.storeUnavailable`
    /// if it cannot be opened; nothing is ever deleted.
    static func openLive(preferences: AppPreferences) async throws -> AppDependencies {
        let url: URL
        do {
            url = try PersistenceController.defaultStoreURL()
        } catch {
            throw PersistenceError.storeUnavailable(error.localizedDescription)
        }
        // A new controller for every attempt, so a failed open leaves no half-loaded stack behind.
        let controller = PersistenceController(storeURL: url)
        try await controller.load(preferences: preferences)
        return assemble(controller: controller, preferences: preferences, center: SystemNotificationCenter())
    }

    /// Wires an opened store to a notification center. Every change goes through the wrapper, so
    /// notifications and the badge follow it. Tests pass a fake center.
    static func assemble(
        controller: PersistenceController,
        preferences: AppPreferences,
        center: any NotificationCentering
    ) -> AppDependencies {
        let base = CoreDataRepository(controller: controller, preferences: preferences)
        let notifications = NotificationClient(
            center: center, actionSource: StoreNotificationActionSource(expenses: base, catalog: base))
        let badge = PendingBadgeUpdater(center: center, pendingCount: { try await base.pending().count })
        return AppDependencies(
            repository: NotifyingRepository(base: base, notifications: notifications, badge: badge),
            preferences: preferences,
            controller: controller,
            pendingBadge: badge,
            quickSets: base,
            categories: base,
            cards: base,
            notifications: notifications,
            destructive: DestructiveActionCoordinator(data: base, notifications: notifications, badge: badge)
        )
    }
}

/// Opens the store at launch and again on Retry (design: "Store migration/open failure").
@MainActor
@Observable
final class AppBootstrapper {
    enum State: Equatable {
        case loading
        case ready
        /// The store could not be opened. The message is shown with a Retry button.
        case failed(String)
    }

    typealias Opener = @MainActor () async throws -> AppDependencies

    private(set) var state: State = .loading
    private(set) var dependencies: AppDependencies?
    @ObservationIgnored private let opener: Opener
    /// The attempt that is running now. A second caller waits for it instead of returning early,
    /// so the Shortcuts intent and the first scene never both open the store, and the intent never
    /// sees "no dependencies" just because the UI started opening first.
    @ObservationIgnored private var inFlight: Task<Void, Never>?

    init(opener: @escaping Opener) {
        self.opener = opener
    }

    /// Opens the store. Does nothing if it is already open; waits for an attempt in progress.
    func start() async {
        guard state != .ready else { return }
        if let inFlight {
            await inFlight.value
            return
        }
        state = .loading
        let task = Task { @MainActor in
            await self.performOpen()
        }
        inFlight = task
        await task.value
        inFlight = nil
    }

    /// Tries again after a failure.
    func retry() async {
        await start()
    }

    private func performOpen() async {
        do {
            dependencies = try await opener()
            state = .ready
        } catch {
            dependencies = nil
            state = .failed(String(describing: error))
        }
    }
}
