import Foundation
import Observation

/// The process-wide objects the root shell is built from.
@MainActor
@Observable
final class AppSession {
    let router: AppRouter
    let bootstrapper: AppBootstrapper
    /// The Undo on offer to the user, shown on Home whatever screen made it.
    let undo: UndoCenter
    /// When the installed build expires; refreshed each time the app becomes active.
    let signing: SigningExpiryModel
    /// Changes whenever stored expenses change, so the Overview reloads without a restart
    /// (requirement 12.7).
    private(set) var dataRevision = 0
    /// Changes every time the app becomes active, so the Overview refreshes after time away.
    private(set) var activationCount = 0

    init(
        router: AppRouter = AppRouter(),
        bootstrapper: AppBootstrapper,
        undo: UndoCenter = UndoCenter(),
        signing: SigningExpiryModel = .unavailable()
    ) {
        self.router = router
        self.bootstrapper = bootstrapper
        self.undo = undo
        self.signing = signing
    }

    /// The one session of this process. The scene and the Shortcuts intent both use it, so the
    /// store is opened exactly once however the process was launched.
    static let shared: AppSession = live()

    /// A session over the real store.
    static func live() -> AppSession {
        // A unit-test host must never open the real store or preferences (see `RuntimeEnvironment`).
        precondition(!RuntimeEnvironment.isHostedByUnitTests, "A unit test reached the live AppSession; inject a test session instead.")
        return AppSession(
            bootstrapper: AppBootstrapper(opener: {
                try await AppDependencies.openLive(preferences: .live)
            }),
            signing: .live()
        )
    }

    /// The repository for work that may start before any screen exists (the capture intent).
    /// Opens the store if needed and shares an attempt that is already running. Throws
    /// `PersistenceError.storeUnavailable` if the store cannot be opened; nothing is deleted.
    func repositoryWhenReady() async throws -> any ExpenseRepository {
        await start()
        guard let repository = bootstrapper.dependencies?.repository else {
            if case .failed(let message) = bootstrapper.state {
                throw PersistenceError.storeUnavailable(message)
            }
            throw PersistenceError.storeUnavailable("not ready")
        }
        return repository
    }

    /// Opens the store and, once it is open, lets the router check payments against it.
    func start() async {
        await bootstrapper.start()
        attachRepositoryIfReady()
    }

    func retry() async {
        await bootstrapper.retry()
        attachRepositoryIfReady()
    }

    /// Called when the app becomes active. A store that was unreadable (for example before the
    /// first unlock after a restart) is opened again, and the visible data is refreshed.
    func sceneBecameActive() async {
        if case .failed = bootstrapper.state {
            await retry()
        }
        activationCount += 1
        // Side by side, so the reinstall notification never holds up the badge (or a payment
        // filed meanwhile, whose badge update queues behind this one).
        async let signingRefresh: Void = signing.refresh()
        // Catches changes made while the app was away (and a permission change in Settings).
        await bootstrapper.dependencies?.pendingBadge?.sync()
        await signingRefresh
    }

    /// Call after any change to expenses.
    func dataDidChange() {
        dataRevision += 1
    }

    /// One value that changes whenever the Overview should reload.
    var refreshToken: Int { dataRevision &+ activationCount &* 1_000_003 }

    private func attachRepositoryIfReady() {
        guard let repository = bootstrapper.dependencies?.repository else { return }
        router.attach { id in
            (try? await repository.expense(id: id)) != nil
        }
    }
}
