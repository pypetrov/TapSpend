import ExpenseCore
import Foundation
@testable import TapSpend

/// A real repository on a throwaway store, for the category screens' models.
struct CategoryFixture {
    let controller: PersistenceController
    let repository: CoreDataRepository
    let preferences: AppPreferences

    static func make() async throws -> CategoryFixture {
        let preferences = TestStore.isolatedPreferences()
        let controller = try await TestStore.make(preferences: preferences)
        return CategoryFixture(
            controller: controller,
            repository: CoreDataRepository(controller: controller, preferences: preferences),
            preferences: preferences
        )
    }

    func destroy() { TestStore.destroy(controller) }

    /// The seeded category with this built-in key.
    func builtIn(_ key: String) -> CategorySnapshot { CategoryCatalog.category(forKey: key)! }

    /// Reduces the default quick set to one category, so archiving it must be refused.
    func makeOnlyDefault(_ id: UUID) async throws {
        for other in try await repository.quickSets().defaultCategoryIDs where other != id {
            try await repository.applyQuickSet(.remove(categoryID: other, from: .defaultSet))
        }
    }
}

/// Runs `body` while `observe` follows the store, then stops it and waits until it has returned, so
/// no reload is still reading the store when the test deletes it. A reload on a deleted store
/// raises an uncatchable Core Data exception that takes the whole test process down.
@MainActor
func observing<T>(_ observe: @escaping @MainActor () async -> Void, during body: () async throws -> T) async throws -> T {
    let task = Task { await observe() }
    do {
        let result = try await body()
        task.cancel()
        await task.value
        return result
    } catch {
        task.cancel()
        await task.value
        throw error
    }
}

/// Polls until `condition` holds, so a test can wait for a live update without a fixed sleep.
@MainActor
func eventually(timeout: Duration = .seconds(5), _ condition: () -> Bool) async -> Bool {
    let deadline = ContinuousClock.now + timeout
    while ContinuousClock.now < deadline {
        if condition() { return true }
        try? await Task.sleep(for: .milliseconds(20))
    }
    return condition()
}
