import CoreData
import ExpenseCore
import Foundation

/// What a repair pass changed. Useful in tests and for private diagnostics.
struct RepairReport: Equatable {
    var removedEntries = 0
    var removedSets = 0
    var createdDefaultSet = false
    var filledDefaultSet = false
    var backfilledAliases = 0
    var removedOrphanAliases = 0

    var changedAnything: Bool { self != RepairReport() }
}

/// Restores the quick-set invariants after a migration or any unexpected state
/// (requirements 3.1, 3.7, 4.4 and 4.6): every set holds 1 to 7 distinct *active* categories, no set
/// is empty, and there is always exactly one non-empty default set. Expenses keep references to
/// archived categories. Cards get an alias each (requirement 24.1) and aliases of missing cards go.
enum StoreRepair {
    static let defaultQuickSetID = UUID(uuidString: "5E7A1C0E-2B6D-5D0B-9E41-3F6D4C8A7B01")!

    @discardableResult
    static func run(in context: NSManagedObjectContext, now: Date) throws -> RepairReport {
        var report = RepairReport()

        let categories = try StoreFetch.all(PersistenceModel.Entity.category, in: context)
        var isActive: [UUID: Bool] = [:]
        for category in categories {
            if let id = category.uuid("id") { isActive[id] = !category.bool("isArchived") }
        }

        let sets = try StoreFetch.all(PersistenceModel.Entity.quickSet, in: context)
        let entries = try StoreFetch.all(
            PersistenceModel.Entity.quickSetEntry, in: context,
            sortedBy: [NSSortDescriptor(key: "position", ascending: true)]
        )
        let setIDs = Set(sets.compactMap { $0.uuid("id") })

        // 1. Entries that point at a missing set, or at a missing or archived category.
        var entriesBySet: [UUID: [NSManagedObject]] = [:]
        for entry in entries {
            guard let setID = entry.uuid("setID"), setIDs.contains(setID),
                  let categoryID = entry.uuid("categoryID"), isActive[categoryID] == true
            else {
                context.delete(entry)
                report.removedEntries += 1
                continue
            }
            entriesBySet[setID, default: []].append(entry)
        }

        // 2. Per set: drop repeats, cap at 7, and renumber positions 0, 1, 2...
        for (setID, setEntries) in entriesBySet {
            var seen = Set<UUID>()
            var kept: [NSManagedObject] = []
            for entry in setEntries {
                guard let categoryID = entry.uuid("categoryID"),
                      seen.insert(categoryID).inserted,
                      kept.count < QuickSetPolicy.maximumCount
                else {
                    context.delete(entry)
                    report.removedEntries += 1
                    continue
                }
                kept.append(entry)
            }
            for (position, entry) in kept.enumerated() where entry.int("position") != position {
                entry.setValue(NSNumber(value: Int32(position)), forKey: "position")
                entry.setValue(now, forKey: "modifiedAt")
            }
            entriesBySet[setID] = kept
        }

        // 3. Extra default sets collapse into one; card sets with no entries are deleted.
        let defaultSets = sets.filter { $0.uuid("cardID") == nil }
        let keeper = defaultSets.first { $0.uuid("id") == defaultQuickSetID } ?? defaultSets.first
        for set in sets {
            guard let id = set.uuid("id") else { context.delete(set); report.removedSets += 1; continue }
            let isDefault = set.uuid("cardID") == nil
            let surplusDefault = isDefault && set !== keeper
            if surplusDefault || (!isDefault && (entriesBySet[id] ?? []).isEmpty) {
                (entriesBySet[id] ?? []).forEach { context.delete($0); report.removedEntries += 1 }
                entriesBySet[id] = []
                context.delete(set)
                report.removedSets += 1
            }
        }

        // 4. There is always a non-empty default set.
        let defaultSet: NSManagedObject
        if let keeper, !keeper.isDeleted {
            defaultSet = keeper
        } else {
            defaultSet = StoreFetch.insert(PersistenceModel.Entity.quickSet, in: context, values: [
                "id": defaultQuickSetID, "cardID": nil, "createdAt": now, "modifiedAt": now,
            ])
            report.createdDefaultSet = true
        }
        let defaultID = defaultSet.uuid("id") ?? defaultQuickSetID
        if (entriesBySet[defaultID] ?? []).isEmpty {
            let activeIDs = categories.compactMap { $0.uuid("id") }.filter { isActive[$0] == true }
            var chosen = CategoryCatalog.suggestedDefaultCategoryIDs.filter { isActive[$0] == true }
            if chosen.isEmpty, let first = activeIDs.first { chosen = [first] }
            for (position, categoryID) in chosen.enumerated() {
                _ = StoreFetch.insert(PersistenceModel.Entity.quickSetEntry, in: context, values: [
                    "id": UUID(), "setID": defaultID, "categoryID": categoryID,
                    "position": NSNumber(value: Int32(position)), "modifiedAt": now,
                ])
            }
            if !report.createdDefaultSet { report.filledDefaultSet = true }
        }

        // 5. Every card has an alias, and no alias belongs to a missing card.
        try repairCardAliases(in: context, report: &report)
        if context.hasChanges { try context.save() }
        return report
    }
}
