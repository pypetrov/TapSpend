import CoreData
import ExpenseCore
import Foundation
import Testing
@testable import TapSpend

private typealias Entity = PersistenceModel.Entity
private let later = Date(timeIntervalSince1970: 1_800_100_000)

@Suite("Persistence store")
struct PersistenceStoreTests {
    @Test func theModelDefinesTheSixRecords() {
        let model = PersistenceModel.makeModel()
        #expect(Set(model.entitiesByName.keys) == [
            Entity.expense, Entity.category, Entity.card, Entity.quickSet, Entity.quickSetEntry, Entity.cardAlias,
        ])
    }

    @Test func expenseAmountsAreStoredAsTextNotNumbers() throws {
        let expense = try #require(PersistenceModel.makeModel().entitiesByName[Entity.expense])
        #expect(expense.attributesByName["amountCanonical"]?.attributeType == .stringAttributeType)
        #expect(expense.attributesByName["currencyCode"]?.attributeType == .stringAttributeType)
    }

    @Test func identifiersAndWalletNamesAreUnique() throws {
        let model = PersistenceModel.makeModel()
        for name in model.entitiesByName.keys {
            let constraints = (model.entitiesByName[name]?.uniquenessConstraints ?? []).compactMap { $0 as? [String] }
            #expect(constraints.contains(["id"]), "\(name) must have a unique id")
        }
        let card = try #require(model.entitiesByName[Entity.card])
        #expect(card.uniquenessConstraints.compactMap { $0 as? [String] }.contains(["normalizedWalletName"]))
    }

    @Test func theFilterColumnsAreIndexed() throws {
        let expense = try #require(PersistenceModel.makeModel().entitiesByName[Entity.expense])
        let indexed = Set(expense.indexes.map(\.name))
        for column in ["paymentDate", "categoryID", "cardID", "normalizedMerchant"] {
            #expect(indexed.contains("\(Entity.expense)_\(column)"))
        }
    }

    @Test func theStoreOpensAsSQLiteAndIsProtectedUntilFirstUnlock() async throws {
        let controller = try await TestStore.make()
        defer { TestStore.destroy(controller) }
        #expect(FileManager.default.fileExists(atPath: controller.storeURL.path))
        let description = try #require(controller.container.persistentStoreDescriptions.first)
        #expect(description.type == NSSQLiteStoreType)
        #expect(description.shouldMigrateStoreAutomatically)
        #expect(description.shouldInferMappingModelAutomatically)
        let protection = description.options[NSPersistentStoreFileProtectionKey] as? String
        #expect(protection == FileProtectionType.completeUntilFirstUserAuthentication.rawValue)
    }

    @Test func anUnopenableStoreReportsAClearErrorInsteadOfDeletingAnything() async throws {
        // A folder where the database file should be: opening fails, and nothing may be deleted.
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("not-a-database-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let marker = folder.appendingPathComponent("keep.txt")
        FileManager.default.createFile(atPath: marker.path, contents: Data("precious".utf8))
        defer { try? FileManager.default.removeItem(at: folder) }

        let controller = PersistenceController(storeURL: folder)
        await #expect(throws: PersistenceError.self) {
            try await controller.load(preferences: TestStore.isolatedPreferences())
        }
        #expect(FileManager.default.contents(atPath: marker.path) == Data("precious".utf8))
    }
}

@Suite("Seeding")
struct SeedingTests {
    @Test func seedsAllBuiltInCategories() async throws {
        let controller = try await TestStore.make()
        defer { TestStore.destroy(controller) }
        let names = try await TestStore.perform(controller) { context in
            try StoreFetch.all(Entity.category, in: context).compactMap { $0.string("name") }
        }
        #expect(Set(names) == Set(CategoryCatalog.builtIn.map(\.name)))
        #expect(names.count == 22)
    }

    @Test func seedsTheSuggestedDefaultQuickSetInOrder() async throws {
        let controller = try await TestStore.make()
        defer { TestStore.destroy(controller) }
        let ids = try await TestStore.perform(controller) { context in
            let set = try #require(try StoreFetch.first(Entity.quickSet, in: context, where: NSPredicate(format: "cardID == nil")))
            let setID = try #require(set.uuid("id"))
            return try StoreFetch.all(Entity.quickSetEntry, in: context,
                                      where: NSPredicate(format: "setID == %@", setID as CVarArg),
                                      sortedBy: [NSSortDescriptor(key: "position", ascending: true)])
                .compactMap { $0.uuid("categoryID") }
        }
        #expect(ids == CategoryCatalog.suggestedDefaultCategoryIDs)
        #expect(ids.count == 5)
    }

    @Test func recordsTheSeedVersion() async throws {
        let preferences = TestStore.isolatedPreferences()
        #expect(preferences.categorySeedVersion == 0)
        let controller = try await TestStore.make(preferences: preferences)
        defer { TestStore.destroy(controller) }
        #expect(preferences.categorySeedVersion == StoreSeeder.currentVersion)
    }

    @Test func seedingAgainChangesNothing() async throws {
        let controller = try await TestStore.make()
        defer { TestStore.destroy(controller) }
        try await StoreSeeder.seedAndRepair(in: controller, preferences: TestStore.isolatedPreferences(), now: later)
        let counts = try await TestStore.perform(controller) { context in
            [try StoreFetch.count(Entity.category, in: context),
             try StoreFetch.count(Entity.quickSet, in: context),
             try StoreFetch.count(Entity.quickSetEntry, in: context)]
        }
        #expect(counts == [22, 1, 5])
    }

    @Test func userEditsSurviveReseeding() async throws {
        let controller = try await TestStore.make()
        defer { TestStore.destroy(controller) }
        let groceries = try #require(CategoryCatalog.category(forKey: "groceries")).id
        let tech = try #require(CategoryCatalog.category(forKey: "tech")).id

        try await TestStore.perform(controller) { context in
            let renamed = try #require(try StoreFetch.first(Entity.category, in: context, where: NSPredicate(format: "id == %@", groceries as CVarArg)))
            renamed.setValue("Supermarket", forKey: "name")
            let archived = try #require(try StoreFetch.first(Entity.category, in: context, where: NSPredicate(format: "id == %@", tech as CVarArg)))
            archived.setValue(true, forKey: "isArchived")
            try context.save()
        }
        try await StoreSeeder.seedAndRepair(in: controller, preferences: TestStore.isolatedPreferences(), now: later)

        let result = try await TestStore.perform(controller) { context in
            let renamed = try StoreFetch.first(Entity.category, in: context, where: NSPredicate(format: "id == %@", groceries as CVarArg))
            let archived = try StoreFetch.first(Entity.category, in: context, where: NSPredicate(format: "id == %@", tech as CVarArg))
            return [renamed?.string("name") ?? "", archived?.bool("isArchived") == true ? "archived" : "active"]
        }
        #expect(result == ["Supermarket", "archived"])
    }
}

@Suite("Store repair")
struct StoreRepairTests {
    private func defaultSetID(_ context: NSManagedObjectContext) throws -> UUID {
        let set = try #require(try StoreFetch.first(Entity.quickSet, in: context, where: NSPredicate(format: "cardID == nil")))
        return try #require(set.uuid("id"))
    }

    private func addEntry(_ context: NSManagedObjectContext, set: UUID, category: UUID, position: Int) {
        _ = StoreFetch.insert(Entity.quickSetEntry, in: context, values: [
            "id": UUID(), "setID": set, "categoryID": category,
            "position": NSNumber(value: Int32(position)), "modifiedAt": later,
        ])
    }

    @Test func removesEntriesForMissingAndArchivedCategories() async throws {
        let controller = try await TestStore.make()
        defer { TestStore.destroy(controller) }
        let tech = try #require(CategoryCatalog.category(forKey: "tech")).id

        let report = try await TestStore.perform(controller) { context in
            let setID = try defaultSetID(context)
            addEntry(context, set: setID, category: UUID(), position: 5)           // no such category
            addEntry(context, set: setID, category: tech, position: 6)             // will be archived
            let archived = try #require(try StoreFetch.first(Entity.category, in: context, where: NSPredicate(format: "id == %@", tech as CVarArg)))
            archived.setValue(true, forKey: "isArchived")
            try context.save()
            return try StoreRepair.run(in: context, now: later)
        }
        #expect(report.removedEntries == 2)
        let remaining = try await TestStore.perform(controller) { try StoreFetch.count(Entity.quickSetEntry, in: $0) }
        #expect(remaining == 5)
    }

    @Test func deletesCardSetsThatAreEmptyOrBecomeEmpty() async throws {
        let controller = try await TestStore.make()
        defer { TestStore.destroy(controller) }
        let tech = try #require(CategoryCatalog.category(forKey: "tech")).id

        let report = try await TestStore.perform(controller) { context in
            let emptySet = UUID(), archivedOnlySet = UUID()
            for id in [emptySet, archivedOnlySet] {
                _ = StoreFetch.insert(Entity.quickSet, in: context, values: ["id": id, "cardID": UUID(), "createdAt": later, "modifiedAt": later])
            }
            addEntry(context, set: archivedOnlySet, category: tech, position: 0)
            let archived = try #require(try StoreFetch.first(Entity.category, in: context, where: NSPredicate(format: "id == %@", tech as CVarArg)))
            archived.setValue(true, forKey: "isArchived")
            try context.save()
            return try StoreRepair.run(in: context, now: later)
        }
        #expect(report.removedSets == 2)
        let sets = try await TestStore.perform(controller) { try StoreFetch.count(Entity.quickSet, in: $0) }
        #expect(sets == 1)
    }

    @Test func rebuildsAMissingDefaultSet() async throws {
        let controller = try await TestStore.make()
        defer { TestStore.destroy(controller) }
        let report = try await TestStore.perform(controller) { context in
            for object in try StoreFetch.all(Entity.quickSet, in: context) + StoreFetch.all(Entity.quickSetEntry, in: context) {
                context.delete(object)
            }
            try context.save()
            return try StoreRepair.run(in: context, now: later)
        }
        #expect(report.createdDefaultSet)
        let ids = try await TestStore.perform(controller) { context in
            try StoreFetch.all(Entity.quickSetEntry, in: context, sortedBy: [NSSortDescriptor(key: "position", ascending: true)])
                .compactMap { $0.uuid("categoryID") }
        }
        #expect(ids == CategoryCatalog.suggestedDefaultCategoryIDs)
    }

    @Test func refillsAnEmptyDefaultSet() async throws {
        let controller = try await TestStore.make()
        defer { TestStore.destroy(controller) }
        let report = try await TestStore.perform(controller) { context in
            for entry in try StoreFetch.all(Entity.quickSetEntry, in: context) { context.delete(entry) }
            try context.save()
            return try StoreRepair.run(in: context, now: later)
        }
        #expect(report.filledDefaultSet)
        #expect(!report.createdDefaultSet)
        let count = try await TestStore.perform(controller) { try StoreFetch.count(Entity.quickSetEntry, in: $0) }
        #expect(count == 5)
    }

    @Test func dropsRepeatsCapsAtSevenAndRenumbers() async throws {
        let controller = try await TestStore.make()
        defer { TestStore.destroy(controller) }
        let ids = CategoryCatalog.builtIn.map(\.id)

        let positions = try await TestStore.perform(controller) { context in
            let setID = try defaultSetID(context)
            for entry in try StoreFetch.all(Entity.quickSetEntry, in: context) { context.delete(entry) }
            // 9 entries with a repeat, positions deliberately out of order and gappy.
            let sequence = [ids[0], ids[1], ids[1], ids[2], ids[3], ids[4], ids[5], ids[6], ids[7]]
            for (index, category) in sequence.enumerated() { addEntry(context, set: setID, category: category, position: index * 3) }
            try context.save()
            try StoreRepair.run(in: context, now: later)
            return try StoreFetch.all(Entity.quickSetEntry, in: context, sortedBy: [NSSortDescriptor(key: "position", ascending: true)])
                .map { $0.int("position") }
        }
        #expect(positions == Array(0..<7))
    }

    @Test func aHealthyStoreNeedsNoRepair() async throws {
        let controller = try await TestStore.make()
        defer { TestStore.destroy(controller) }
        let report = try await TestStore.perform(controller) { try StoreRepair.run(in: $0, now: later) }
        #expect(!report.changedAnything)
    }
}
