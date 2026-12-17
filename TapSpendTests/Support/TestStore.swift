import CoreData
import ExpenseCore
import Foundation
@testable import TapSpend

/// Creates throwaway stores for tests. Each one is a real SQLite file in its own temporary folder
/// so uniqueness constraints and file protection behave exactly as in the app.
enum TestStore {
    static func isolatedPreferences() -> AppPreferences {
        _ = LiveDomainGuard.baseline
        let suite = "tapspend.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return AppPreferences(defaults: defaults)
    }

    static func make(preferences: AppPreferences? = nil, now: Date = Date(timeIntervalSince1970: 1_800_000_000)) async throws -> PersistenceController {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("tapspend-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let controller = PersistenceController(storeURL: directory.appendingPathComponent("Test.sqlite"))
        try await controller.load(preferences: preferences ?? isolatedPreferences(), now: now)
        return controller
    }

    static func destroy(_ controller: PersistenceController) {
        try? FileManager.default.removeItem(at: controller.storeURL.deletingLastPathComponent())
    }

    /// Runs a block on a fresh command context and returns its result.
    static func perform<T: Sendable>(
        _ controller: PersistenceController,
        _ body: @escaping @Sendable (NSManagedObjectContext) throws -> T
    ) async throws -> T {
        let context = controller.newCommandContext()
        return try await context.perform { try body(context) }
    }
}
