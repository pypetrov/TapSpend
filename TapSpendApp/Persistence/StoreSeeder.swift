import CoreData
import ExpenseCore
import Foundation

/// Seeds the built-in categories and the default quick set (requirements 1.3, 2.1 and 3.1).
///
/// Idempotent: running it again adds only what is missing and never overwrites what the user
/// changed. A later app version that adds a built-in category gets it on the next launch.
enum StoreSeeder {
    /// Bump when the built-in catalog gains categories.
    static let currentVersion = 1

    static func seedAndRepair(in controller: PersistenceController, preferences: AppPreferences, now: Date) async throws {
        let context = controller.newCommandContext()
        try await context.perform {
            try insertMissingCategories(in: context, now: now)
            try StoreRepair.run(in: context, now: now)
            if context.hasChanges { try context.save() }
        }
        preferences.categorySeedVersion = currentVersion
    }

    /// Brings every built-in category back to its seeded name, symbol and color, active, and inserts
    /// the ones that are missing. Used by Reset all data (requirement 25.9). Saved by the caller.
    static func restoreBuiltInCategories(in context: NSManagedObjectContext, now: Date) throws {
        var records: [UUID: NSManagedObject] = [:]
        for record in try StoreFetch.all(PersistenceModel.Entity.category, in: context) {
            if let id = record.uuid("id") { records[id] = record }
        }
        for category in CategoryCatalog.builtIn {
            guard let record = records[category.id] else { continue }
            record.setValue(category.builtInKey, forKey: "builtInKey")
            record.setValue(category.name, forKey: "name")
            record.setValue(category.symbolName, forKey: "symbolName")
            record.setValue(category.colorToken, forKey: "colorToken")
            record.setValue(false, forKey: "isArchived")
            record.setValue(now, forKey: "modifiedAt")
        }
        try insertMissingCategories(in: context, now: now)
    }

    private static func insertMissingCategories(in context: NSManagedObjectContext, now: Date) throws {
        let existing = Set(try StoreFetch.all(PersistenceModel.Entity.category, in: context).compactMap { $0.uuid("id") })
        for category in CategoryCatalog.builtIn where !existing.contains(category.id) {
            _ = StoreFetch.insert(PersistenceModel.Entity.category, in: context, values: [
                "id": category.id, "builtInKey": category.builtInKey, "name": category.name,
                "symbolName": category.symbolName, "colorToken": category.colorToken,
                "isArchived": false, "createdAt": now, "modifiedAt": now,
            ])
        }
        // Saved by the caller together with the repair pass.
    }
}
