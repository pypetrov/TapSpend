import AppIntents
import ExpenseCore
import Foundation
@testable import TapSpend

/// What the app looked like at one instant: how many payments were stored and which screen the
/// router was showing. Used to prove that a payment is saved before it is presented or announced.
struct StoreMoment: Equatable {
    let pendingCount: Int
    let presented: AppRoute?
}

/// A payment logged through the real intent, with the dialog the intent returned.
struct LoggedPayment {
    let expense: ExpenseSnapshot
    let dialog: String
}

/// The real capture path on a throwaway SQLite store: `AppSession` (store, router), the notifying
/// repository, badge updater and notification client over a fake notification center, and a
/// `CaptureCoordinator` wired exactly like the intent's. Only the system edges are scripted:
/// the foreground state, the foreground request and the notification center.
@MainActor
final class CaptureRig {
    let center: FakeNotificationCenter
    /// The preferences of this installation; they outlive every `relaunch()`.
    let preferences: AppPreferences
    private(set) var session: AppSession
    var router: AppRouter { session.router }

    /// What `foregroundState` reports to the coordinator.
    var foreground: ForegroundState
    /// What the system answers when the coordinator asks to continue in the foreground.
    var continuation: Result<Void, any Error> = .success(())

    private(set) var continuationRequests = 0
    private(set) var momentAtContinuation: StoreMoment?
    private(set) var momentAtNotification: StoreMoment?

    /// The signing model every session of this rig shares, as the installed build's profile would survive a relaunch.
    private let signing: SigningExpiryModel
    private var controller: PersistenceController

    /// Builds the signing model over the rig's notification center, so the test can inject a profile and a clock.
    typealias SigningSetup = @MainActor (FakeNotificationCenter) -> SigningExpiryModel

    /// Opens the store and, unless `sceneReady` is false, reports the scene as ready.
    static func make(
        permission: NotificationPermission = .allowedWithBadge,
        foreground: ForegroundState = .active,
        sceneReady: Bool = true,
        undoClock: any UndoClock = SystemUndoClock(),
        signing: SigningSetup = { _ in .unavailable() }
    ) async throws -> CaptureRig {
        let preferences = TestStore.isolatedPreferences()
        let controller = try await TestStore.make(preferences: preferences)
        let center = FakeNotificationCenter(permission)
        let signingModel = signing(center)
        let session = await launchSession(
            controller: controller, preferences: preferences, center: center, sceneReady: sceneReady, undoClock: undoClock,
            signing: signingModel)
        let rig = CaptureRig(
            center: center, session: session, signing: signingModel, controller: controller, preferences: preferences,
            foreground: foreground)
        await center.observeAdds { [weak rig] _ in await rig?.recordNotificationMoment() }
        return rig
    }

    /// What the app does at launch: opens the dependencies over an opened store and shows the scene.
    private static func launchSession(
        controller: PersistenceController, preferences: AppPreferences, center: FakeNotificationCenter, sceneReady: Bool,
        undoClock: any UndoClock = SystemUndoClock(), signing: SigningExpiryModel = .unavailable()
    ) async -> AppSession {
        let session = AppSession(bootstrapper: AppBootstrapper(opener: {
            AppDependencies.assemble(controller: controller, preferences: preferences, center: center)
        }), undo: UndoCenter(clock: undoClock), signing: signing)
        await session.start()
        if sceneReady { await session.router.sceneDidBecomeReady() }
        return session
    }
    private init(
        center: FakeNotificationCenter, session: AppSession, signing: SigningExpiryModel,
        controller: PersistenceController, preferences: AppPreferences, foreground: ForegroundState
    ) {
        self.center = center
        self.session = session
        self.signing = signing
        self.controller = controller
        self.preferences = preferences
        self.foreground = foreground
    }

    func destroy() { TestStore.destroy(controller) }
    /// Makes the SQLite store refuse every save, as a full disk would, so a test can show a command changes nothing
    /// when its save fails. Reads still work.
    func setStoreReadOnly(_ readOnly: Bool) {
        for store in controller.container.persistentStoreCoordinator.persistentStores { store.isReadOnly = readOnly }
    }
    // MARK: Launching
    /// What the screens are built from once the store is open.
    var dependencies: AppDependencies { session.bootstrapper.dependencies! }
    /// The onboarding state the next screen would start from, read from this installation's preferences.
    func makeOnboarding() -> OnboardingCoordinator { OnboardingCoordinator(preferences: dependencies.preferences) }
    /// Ends the process and starts the app again: the same store file, preferences and notification
    /// center, with a new Core Data stack, session and router. Whatever survives is what a user
    /// would find after closing and reopening the app.
    func relaunch(sceneReady: Bool = true) async throws {
        _ = try await reopenStore()
        session = await Self.launchSession(
            controller: controller, preferences: preferences, center: center, sceneReady: sceneReady, signing: signing)
    }

    // MARK: Capture

    /// The coordinator the intent would build, with the system edges taken from this rig.
    func makeCoordinator() -> CaptureCoordinator {
        CaptureCoordinator.wired(
            to: session,
            notifier: SessionFallbackNotifier(session: session, fallback: NotificationClient(center: center)),
            preferences: preferences,
            foregroundState: { [unowned self] in foreground },
            continueInForeground: { [unowned self] in try await requestForeground() }
        )
    }

    /// Runs `LogApplePayPaymentIntent.perform()` itself and returns the stored payment and dialog.
    func log(
        amount: String? = "12.50", merchant: String? = "Lidl", cardName: String? = "UBB Visa", walletLabel: String? = nil
    ) async throws -> LoggedPayment {
        let known = Set(try await pending().map(\.id))
        let intent = LogApplePayPaymentIntent(amount: amount, merchant: merchant, cardName: cardName, walletLabel: walletLabel)
        let result = try await IntentCoordinator.$factory.withValue({ [self] _ in makeCoordinator() }) {
            try await intent.perform()
        }
        guard let expense = try await pending().first(where: { !known.contains($0.id) }) else { throw TestFailure() }
        return LoggedPayment(expense: expense, dialog: ReflectedText.of(result))
    }

    // MARK: Observation

    var repository: any ExpenseRepository { session.bootstrapper.dependencies!.repository }

    func pending() async throws -> [ExpenseSnapshot] { try await repository.pending() }

    /// Any built-in category, for assigning a payment.
    var someCategoryID: UUID { CategoryCatalog.category(forKey: "food")!.id }

    /// The route the app opens when the user taps `notification`.
    func route(for notification: LocalNotificationRequest) -> AppRoute {
        NotificationResponseRouting.route(
            userInfo: notification.userInfo as [AnyHashable: Any], identifier: notification.identifier)
    }

    /// What the user sees after tapping `notification`: the router opens the route the response maps to.
    func tap(_ notification: LocalNotificationRequest) async {
        await router.open(route(for: notification))
    }

    // MARK: Durability

    /// Closes the store the way a process exit would, then opens the same SQLite file with a new
    /// Core Data stack. What this repository returns is what the next app launch would find on disk.
    func reopenStore() async throws -> CoreDataRepository {
        let coordinator = controller.container.persistentStoreCoordinator
        for store in coordinator.persistentStores { try coordinator.remove(store) }
        let reopened = PersistenceController(storeURL: controller.storeURL)
        try await reopened.load(preferences: preferences)
        controller = reopened
        return CoreDataRepository(controller: reopened, preferences: preferences)
    }

    /// The notification currently delivered for the payment, if any.
    func notification(for expense: ExpenseSnapshot) async -> LocalNotificationRequest? {
        await center.notification(for: expense.id)
    }

    // MARK: Scripted system edges

    private func requestForeground() async throws {
        continuationRequests += 1
        momentAtContinuation = await currentMoment()
        try continuation.get()
    }

    private func recordNotificationMoment() async {
        momentAtNotification = await currentMoment()
    }

    private func currentMoment() async -> StoreMoment {
        StoreMoment(pendingCount: (try? await pending().count) ?? -1, presented: router.presented)
    }
}

/// The text inside an opaque value, found by reflection. App Intents results expose their dialog
/// only through system types, so the tests read every string they contain.
enum ReflectedText {
    static func of(_ value: Any) -> String {
        var found = [String(reflecting: value)]
        collect(Mirror(reflecting: value), into: &found, depth: 0)
        return found.joined(separator: "\n")
    }

    private static func collect(_ mirror: Mirror, into found: inout [String], depth: Int) {
        guard depth < 6 else { return }
        for child in mirror.children {
            if let text = child.value as? String { found.append(text) }
            collect(Mirror(reflecting: child.value), into: &found, depth: depth + 1)
        }
    }
}
