import CoreData
import ExpenseCore
import Foundation

/// The commands of `DataManaging` on the real store. Every command stages all its changes in one
/// command context and saves once (`run`), so it either happens completely or not at all.
extension CoreDataRepository: DataManaging {
    private typealias Entity = PersistenceModel.Entity

    func countExpenses(in interval: DateInterval) async throws -> Int {
        try await run { context in
            try StoreFetch.count(Entity.expense, in: context, where: Self.dated(in: interval))
        }
    }

    func deleteExpenses(ids: Set<UUID>) async throws -> DestructiveReceipt {
        try await run { context in
            guard !ids.isEmpty else { return DestructiveReceipt() }
            let predicate = NSPredicate(format: "id IN %@", Array(ids) as NSArray)
            return try Self.removeExpenses(matching: predicate, in: context)
        }
    }

    func deleteExpenses(in interval: DateInterval) async throws -> DestructiveReceipt {
        try await run { context in try Self.removeExpenses(matching: Self.dated(in: interval), in: context) }
    }

    func deleteCard(id: UUID, at date: Date) async throws -> DestructiveReceipt {
        try await run { context in
            let card = try Self.cardRecord(id, in: context)
            let ownedByCard = NSPredicate(format: "cardID == %@", id as CVarArg)
            // The payments stay and show as "Unknown card" (25.7).
            for expense in try StoreFetch.all(Entity.expense, in: context, where: ownedByCard) {
                expense.setValue(nil, forKey: "cardID")
                expense.setValue(date, forKey: "modifiedAt")
            }
            for alias in try StoreFetch.all(Entity.cardAlias, in: context, where: ownedByCard) { context.delete(alias) }
            for quickSet in try StoreFetch.all(Entity.quickSet, in: context, where: ownedByCard) {
                try Self.deleteQuickSet(quickSet, in: context)
            }
            context.delete(card)
            return DestructiveReceipt(removedCardIDs: [id])
        }
    }

    func resetAllData(at date: Date) async throws -> DestructiveReceipt {
        try await run { context in
            var receipt = try Self.removeExpenses(matching: nil, in: context)
            receipt.isReset = true
            for card in try StoreFetch.all(Entity.card, in: context) {
                if let id = card.uuid("id") { receipt.removedCardIDs.insert(id) }
                context.delete(card)
            }
            for alias in try StoreFetch.all(Entity.cardAlias, in: context) { context.delete(alias) }
            for category in try StoreFetch.all(Entity.category, in: context, where: NSPredicate(format: "builtInKey == nil")) {
                if let id = category.uuid("id") { receipt.removedCategoryIDs.insert(id) }
                context.delete(category)
            }
            try StoreSeeder.restoreBuiltInCategories(in: context, now: date)
            // Every card set goes with its card; the default set becomes the suggested categories (25.10).
            try Self.persist(QuickSetState(defaultCategoryIDs: CategoryCatalog.suggestedDefaultCategoryIDs), in: context, now: date)
            return receipt
        }
    }

    func snapshotAll(at date: Date, appVersion: String) async throws -> BackupDocument {
        try await run { context in
            let expenses = try StoreFetch.all(Entity.expense, in: context).compactMap(RecordMapping.expense(from:))
            // A fixed order, so the same data always makes the same file.
            let ordered = expenses.sorted {
                $0.paymentDate != $1.paymentDate ? $0.paymentDate < $1.paymentDate : $0.id.uuidString < $1.id.uuidString
            }
            return BackupDocument(createdAt: date, appVersion: appVersion, categories: try Self.loadCategories(context),
                                  cards: try Self.loadCards(context), quickSets: try Self.loadQuickSets(context),
                                  expenses: ordered)
        }
    }

    func restore(_ document: BackupDocument, at date: Date) async throws -> DestructiveReceipt {
        try await run { context in
            // First everything goes, as in Reset all data, including the built-in categories: the file has them
            // with their names and archive state.
            var receipt = try Self.removeExpenses(matching: nil, in: context)
            receipt.isReset = true
            let restoredCards = Set(document.cards.map(\.id))
            let restoredCategories = Set(document.categories.map(\.id))
            for card in try StoreFetch.all(Entity.card, in: context) {
                if let id = card.uuid("id"), !restoredCards.contains(id) { receipt.removedCardIDs.insert(id) }
                context.delete(card)
            }
            for alias in try StoreFetch.all(Entity.cardAlias, in: context) { context.delete(alias) }
            for category in try StoreFetch.all(Entity.category, in: context) {
                if let id = category.uuid("id"), !restoredCategories.contains(id) { receipt.removedCategoryIDs.insert(id) }
                context.delete(category)
            }
            for entry in try StoreFetch.all(Entity.quickSetEntry, in: context) { context.delete(entry) }
            for quickSet in try StoreFetch.all(Entity.quickSet, in: context) { context.delete(quickSet) }
            // Then the file's records. Categories, cards and aliases are read back ordered by creation time, so each
            // gets a creation time one millisecond after the one before, which keeps the file's order.
            func moment(_ index: Int) -> Date { date.addingTimeInterval(Double(index) / 1000) }
            for (index, category) in document.categories.enumerated() {
                _ = StoreFetch.insert(Entity.category, in: context, values: [
                    "id": category.id, "builtInKey": category.builtInKey, "name": category.name,
                    "symbolName": category.symbolName, "colorToken": category.colorToken,
                    "isArchived": category.isArchived, "createdAt": moment(index), "modifiedAt": date,
                ])
            }
            var aliasIndex = 0
            for (index, card) in document.cards.enumerated() {
                _ = StoreFetch.insert(Entity.card, in: context, values: [
                    "id": card.id, "walletName": card.walletName, "normalizedWalletName": card.normalizedWalletName,
                    "displayName": card.displayName, "colorToken": card.colorToken,
                    "createdAt": moment(index), "modifiedAt": date,
                ])
                for alias in card.aliases {
                    RecordMapping.insert(alias, for: card.id, in: context, now: moment(aliasIndex))
                    aliasIndex += 1
                }
            }
            try Self.persist(document.quickSets, in: context, now: date)
            for expense in document.expenses {
                RecordMapping.write(expense, to: StoreFetch.insert(Entity.expense, in: context, values: [:]))
            }
            return receipt
        }
    }

    // MARK: - Helpers
    /// The same half-open interval the Period_Resolver and Activity use.
    private static func dated(in interval: DateInterval) -> NSPredicate {
        NSPredicate(format: "paymentDate >= %@ AND paymentDate < %@", interval.start as NSDate, interval.end as NSDate)
    }

    /// Deletes the payments matching `predicate` (all when nil) and reports which were pending.
    private static func removeExpenses(matching predicate: NSPredicate?, in context: NSManagedObjectContext) throws -> DestructiveReceipt {
        var receipt = DestructiveReceipt()
        for expense in try StoreFetch.all(Entity.expense, in: context, where: predicate) {
            guard let id = expense.uuid("id") else { continue }
            receipt.removedExpenseIDs.insert(id)
            if expense.uuid("categoryID") == nil { receipt.removedPendingIDs.insert(id) }
            context.delete(expense)
        }
        return receipt
    }
}
