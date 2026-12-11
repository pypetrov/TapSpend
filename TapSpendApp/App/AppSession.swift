import Foundation
import Observation

/// The process-wide objects the root shell is built from.
@MainActor
@Observable
final class AppSession {
    let router: AppRouter
    let bootstrapper: AppBootstrapper
    /// Changes whenever stored expenses change, so the Overview reloads without a restart
    /// (requirement 12.7).
    private(set) var dataRevision = 0
    /// Changes every time the app becomes active, so the Overview refreshes after time away.
    private(set) var activationCount = 0

    init(router: AppRouter = AppRouter(), bootstrapper: AppBootstrapper) {
        self.router = router
        self.bootstrapper = bootstrapper
    }

    /// The default session used by the app: the real store.
    static func live() -> AppSession {
        AppSession(bootstrapper: AppBootstrapper(opener: { try await AppDependencies.openLive() }))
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
