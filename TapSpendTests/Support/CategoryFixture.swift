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
