import CoreData
import ExpenseCore
import Foundation
@testable import TapSpend
/// Writes a store file the way the first release did, with the version 1 model and no alias
/// records, so migration tests start from a real file on disk rather than from a fake.
enum LegacyStoreV1 {
    /// Creates the SQLite file at `url`, fills it and closes it again.
    static func write(at url: URL, cards: [CardSnapshot], expenses: [ExpenseSnapshot], now: Date) throws {
        let coordinator = NSPersistentStoreCoordinator(managedObjectModel: PersistenceModel.makeModel(version: .v1))
        let store = try coordinator.addPersistentStore(ofType: NSSQLiteStoreType, configurationName: nil, at: url, options: nil)
        let context = NSManagedObjectContext(concurrencyType: .privateQueueConcurrencyType)
        context.persistentStoreCoordinator = coordinator
        try context.performAndWait {
            for card in cards {
                _ = StoreFetch.insert(PersistenceModel.Entity.card, in: context, values: [
                    "id": card.id, "walletName": card.walletName, "normalizedWalletName": card.normalizedWalletName,
                    "displayName": card.displayName, "colorToken": card.colorToken, "createdAt": now, "modifiedAt": now,
                ])
            }
            for expense in expenses {
                RecordMapping.write(expense, to: NSEntityDescription.insertNewObject(
                    forEntityName: PersistenceModel.Entity.expense, into: context))
            }
            try context.save()
        }
        try coordinator.remove(store)
    }
}
