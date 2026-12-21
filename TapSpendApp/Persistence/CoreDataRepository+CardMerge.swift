import CoreData
import ExpenseCore
import Foundation
/// Merging one card into another (requirement 24). `CardRegistry.merging` decides what the merge
/// means and returns a plan; this file only carries the plan out on the stored records.
extension CoreDataRepository {
    private typealias Entity = PersistenceModel.Entity
    /// Moves everything of the source card to the target and deletes the source, in one transaction:
    /// a failure anywhere saves nothing. Throws `RepositoryError.card(.sameCard)` or
    /// `RepositoryError.card(.unknownCard)` when the two cards cannot be merged.
    func mergeCard(_ sourceID: UUID, into targetID: UUID, at date: Date = Date()) async throws {
        try await run { context in
            try Self.applyMerge(of: sourceID, into: targetID, in: context, at: date)
        }
    }
    /// Stages the whole merge in `context` without saving, so the caller's single save makes it atomic.
    static func applyMerge(of sourceID: UUID, into targetID: UUID, in context: NSManagedObjectContext, at date: Date) throws {
        let quickSets = try loadQuickSets(context)
        let plan: CardMergePlan
        switch CardRegistry(cards: try loadCards(context))
            .merging(sourceID, into: targetID, targetHasQuickSet: quickSets.cardCategoryIDs[targetID] != nil) {
        case .failure(let error): throw RepositoryError.card(error)
        case .success(let merge): plan = merge
        }
        let ownedBySource = NSPredicate(format: "cardID == %@", plan.sourceID as CVarArg)
        // The payments and the aliases now belong to the target, so its Wallet names keep matching.
        for expense in try StoreFetch.all(Entity.expense, in: context, where: ownedBySource) {
            expense.setValue(plan.targetID, forKey: "cardID")
            expense.setValue(date, forKey: "modifiedAt")
        }
        for alias in try StoreFetch.all(Entity.cardAlias, in: context, where: ownedBySource) {
            alias.setValue(plan.targetID, forKey: "cardID")
        }
        // The source's quick set becomes the target's, unless the target already has one.
        for quickSet in try StoreFetch.all(Entity.quickSet, in: context, where: ownedBySource) {
            if plan.movesQuickSet {
                quickSet.setValue(plan.targetID, forKey: "cardID")
                quickSet.setValue(date, forKey: "modifiedAt")
            } else {
                try deleteQuickSet(quickSet, in: context)
            }
        }
        try cardRecord(plan.targetID, in: context).setValue(date, forKey: "modifiedAt")
        context.delete(try cardRecord(plan.sourceID, in: context))
    }
    private static func deleteQuickSet(_ quickSet: NSManagedObject, in context: NSManagedObjectContext) throws {
        if let setID = quickSet.uuid("id") {
            let entries = try StoreFetch.all(Entity.quickSetEntry, in: context, where: NSPredicate(format: "setID == %@", setID as CVarArg))
            entries.forEach(context.delete)
        }
        context.delete(quickSet)
    }
}
