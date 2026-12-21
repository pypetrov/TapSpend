import CoreData
import Foundation

enum PersistenceError: Error, Equatable, CustomStringConvertible {
    case storeUnavailable(String)

    var description: String {
        switch self {
        case .storeUnavailable(let reason): return "The expense store could not be opened: \(reason)"
        }
    }
}

/// Owns the Core Data stack. The store lives in the app's private container, is protected until
/// the first unlock after a restart (so a payment can be saved while the phone is locked), and
/// migrates between app versions (`StoreMigrator`).
final class PersistenceController: @unchecked Sendable {
    let container: NSPersistentContainer
    let storeURL: URL
    /// The options that protect the store files, also used when a migration writes a new file.
    private let protectionOptions: [AnyHashable: Any]

    var viewContext: NSManagedObjectContext { container.viewContext }

    /// - Parameters:
    ///   - storeURL: where the SQLite file lives.
    ///   - fileProtection: protection class applied to the store files.
    init(storeURL: URL, fileProtection: FileProtectionType = .completeUntilFirstUserAuthentication) {
        self.storeURL = storeURL
        let protection = NSString(string: fileProtection.rawValue)
        protectionOptions = [NSPersistentStoreFileProtectionKey: protection]
        container = NSPersistentContainer(name: "TapSpend", managedObjectModel: PersistenceModel.makeModel())

        let description = NSPersistentStoreDescription(url: storeURL)
        description.type = NSSQLiteStoreType
        description.shouldMigrateStoreAutomatically = true
        description.shouldInferMappingModelAutomatically = true
        description.setOption(protection, forKey: NSPersistentStoreFileProtectionKey)
        container.persistentStoreDescriptions = [description]
    }

    /// The default location: Application Support/TapSpend/TapSpend.sqlite.
    static func defaultStoreURL() throws -> URL {
        let base = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                               appropriateFor: nil, create: true)
        let directory = base.appendingPathComponent("TapSpend", isDirectory: true)
        try FileManager.default.createDirectory(
            at: directory, withIntermediateDirectories: true,
            attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication]
        )
        return directory.appendingPathComponent("TapSpend.sqlite")
    }

    /// Opens the store, then seeds the built-in data and repairs any inconsistency.
    /// Throws `PersistenceError.storeUnavailable` if the file cannot be opened; the caller shows a
    /// retry screen and never deletes the user's data.
    func load(preferences: AppPreferences, now: Date = Date()) async throws {
        do {
            try StoreMigrator.migrateIfNeeded(at: storeURL, options: protectionOptions)
        } catch {
            throw PersistenceError.storeUnavailable(error.localizedDescription)
        }
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            container.loadPersistentStores { _, error in
                if let error {
                    continuation.resume(throwing: PersistenceError.storeUnavailable(error.localizedDescription))
                } else {
                    continuation.resume()
                }
            }
        }

        container.viewContext.automaticallyMergesChangesFromParent = true
        container.viewContext.mergePolicy = NSMergePolicy.mergeByPropertyObjectTrump

        try await StoreSeeder.seedAndRepair(in: self, preferences: preferences, now: now)
    }

    /// A fresh background context configured the way every command uses it.
    func newCommandContext() -> NSManagedObjectContext {
        let context = container.newBackgroundContext()
        context.mergePolicy = NSMergePolicy.mergeByPropertyObjectTrump
        context.undoManager = nil
        return context
    }
}
