import CoreData
import Foundation
/// Brings a store file written by an older build up to the current model.
///
/// The models are built in code, so there is no model bundle for Core Data to find the old version
/// in, and the automatic migration of `loadPersistentStores` cannot be relied on to know the source
/// model. This does the same lightweight migration (an inferred mapping, which is enough while
/// versions only add entities) with the source model named explicitly.
///
/// A store that is already current, missing, or not recognised is left alone: a new store is
/// created by Core Data, and an unrecognised one is reported by it as unopenable, never deleted.
enum StoreMigrator {
    /// - Parameter options: the store options (such as file protection) the migrated file keeps.
    static func migrateIfNeeded(
        at storeURL: URL,
        to version: PersistenceModel.Version = PersistenceModel.currentVersion,
        options: [AnyHashable: Any]? = nil
    ) throws {
        guard FileManager.default.fileExists(atPath: storeURL.path) else { return }
        let metadata = try NSPersistentStoreCoordinator.metadataForPersistentStore(
            ofType: NSSQLiteStoreType, at: storeURL, options: options)
        let destination = PersistenceModel.makeModel(version: version)
        guard !destination.isConfiguration(withName: nil, compatibleWithStoreMetadata: metadata) else { return }
        let sources = PersistenceModel.Version.allCases.filter { $0 != version }.map { PersistenceModel.makeModel(version: $0) }
        guard let source = sources.first(where: { $0.isConfiguration(withName: nil, compatibleWithStoreMetadata: metadata) }) else {
            return
        }
        let mapping = try NSMappingModel.inferredMappingModel(forSourceModel: source, destinationModel: destination)
        // Migrate into a new file beside the store, then swap it in, so a failure leaves the original untouched.
        let migratedURL = storeURL.deletingLastPathComponent().appendingPathComponent("Migrating-\(UUID().uuidString).sqlite")
        defer { removeStoreFiles(at: migratedURL) }
        try NSMigrationManager(sourceModel: source, destinationModel: destination).migrateStore(
            from: storeURL, sourceType: NSSQLiteStoreType, options: options, with: mapping,
            toDestinationURL: migratedURL, destinationType: NSSQLiteStoreType, destinationOptions: options)
        try NSPersistentStoreCoordinator(managedObjectModel: destination).replacePersistentStore(
            at: storeURL, destinationOptions: options, withPersistentStoreFrom: migratedURL,
            sourceOptions: options, type: .sqlite)
    }
    /// A SQLite store is the file plus its write-ahead log and shared-memory companions.
    private static func removeStoreFiles(at url: URL) {
        for suffix in ["", "-wal", "-shm"] {
            try? FileManager.default.removeItem(atPath: url.path + suffix)
        }
    }
}
