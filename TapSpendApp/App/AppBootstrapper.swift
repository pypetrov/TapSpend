import Foundation
import Observation

/// What the screens need once the store is open.
struct AppDependencies: Sendable {
    let repository: any ExpenseRepository
    let preferences: AppPreferences
    /// Keeps the Core Data stack alive for as long as the dependencies are.
    let controller: PersistenceController?

    init(repository: any ExpenseRepository, preferences: AppPreferences, controller: PersistenceController? = nil) {
        self.repository = repository
        self.preferences = preferences
        self.controller = controller
    }

    /// Opens the real store in Application Support. Throws `PersistenceError.storeUnavailable`
    /// if it cannot be opened; nothing is ever deleted.
    static func openLive(preferences: AppPreferences = AppPreferences()) async throws -> AppDependencies {
        let url: URL
        do {
            url = try PersistenceController.defaultStoreURL()
        } catch {
            throw PersistenceError.storeUnavailable(error.localizedDescription)
        }
        // A new controller for every attempt, so a failed open leaves no half-loaded stack behind.
        let controller = PersistenceController(storeURL: url)
        try await controller.load(preferences: preferences)
        return AppDependencies(
            repository: CoreDataRepository(controller: controller, preferences: preferences),
            preferences: preferences,
            controller: controller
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
    @ObservationIgnored private var isOpening = false

    init(opener: @escaping Opener) {
        self.opener = opener
    }

    /// Opens the store. Does nothing if it is already open or an attempt is in progress.
    func start() async {
        guard state != .ready, !isOpening else { return }
        isOpening = true
        defer { isOpening = false }
        state = .loading
        do {
            dependencies = try await opener()
            state = .ready
        } catch {
            dependencies = nil
            state = .failed(String(describing: error))
        }
    }

    /// Tries again after a failure.
    func retry() async {
        await start()
    }
}
