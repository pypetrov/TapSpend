import CoreData
import ExpenseCore
import Foundation

/// Categories, cards and quick sets. The rules live in `ExpenseCore` (and are property-tested there);
/// this layer loads the current values, applies a rule, and writes the result back in one save.
extension CoreDataRepository {
    private typealias Entity = PersistenceModel.Entity

    // MARK: - Categories (requirement 2)

    func categories() async throws -> [CategorySnapshot] {
        try await run { context in try Self.loadCategories(context) }
    }

    @discardableResult
    func addCategory(name: String, symbolName: String, colorToken: String, at date: Date = Date()) async throws -> CategorySnapshot {
        try await run { context in
            let library = CategoryLibrary(categories: try Self.loadCategories(context))
            let id = UUID()
            switch library.adding(name: name, symbolName: symbolName, colorToken: colorToken, id: id) {
            case .failure(let error): throw RepositoryError.category(error)
            case .success(let updated):
                guard let created = updated.category(id: id) else { throw RepositoryError.notFound }
                _ = StoreFetch.insert(Entity.category, in: context, values: [
                    "id": created.id, "builtInKey": nil, "name": created.name,
                    "symbolName": created.symbolName, "colorToken": created.colorToken,
                    "isArchived": false, "createdAt": date, "modifiedAt": date,
                ])
                return created
            }
        }
    }

    func renameCategory(id: UUID, to name: String, at date: Date = Date()) async throws {
        try await run { context in
            let library = CategoryLibrary(categories: try Self.loadCategories(context))
            switch library.renaming(id: id, to: name) {
            case .failure(let error): throw RepositoryError.category(error)
            case .success(let updated):
                let record = try Self.categoryRecord(id, in: context)
                record.setValue(updated.category(id: id)?.name, forKey: "name")
                record.setValue(date, forKey: "modifiedAt")
            }
        }
    }

    func restyleCategory(id: UUID, symbolName: String, colorToken: String, at date: Date = Date()) async throws {
        try await run { context in
            let record = try Self.categoryRecord(id, in: context)
            record.setValue(symbolName, forKey: "symbolName")
            record.setValue(colorToken, forKey: "colorToken")
            record.setValue(date, forKey: "modifiedAt")
        }
    }

    /// Archives a category and removes it from every quick set. Refused if it is the only category
    /// of the default set (requirement 3.6). Expenses keep it (requirement 2.6).
    func archiveCategory(id: UUID, at date: Date = Date()) async throws {
        try await run { context in
            let categories = try Self.loadCategories(context)
            let library = CategoryLibrary(categories: categories)
            let state = try Self.loadQuickSets(context)

            let nextState: QuickSetState
            switch QuickSetPolicy().apply(.archive(categoryID: id), to: state, activeCategoryIDs: library.activeCategoryIDs) {
            case .failure(let error): throw RepositoryError.quickSet(error)
            case .success(let result): nextState = result
            }
            guard case .success = library.archiving(id: id) else { throw RepositoryError.notFound }

            let record = try Self.categoryRecord(id, in: context)
            record.setValue(true, forKey: "isArchived")
            record.setValue(date, forKey: "modifiedAt")
            try Self.persist(nextState, in: context, now: date)
        }
    }

    func restoreCategory(id: UUID, at date: Date = Date()) async throws {
        try await run { context in
            let library = CategoryLibrary(categories: try Self.loadCategories(context))
            if case .failure(let error) = library.restoring(id: id) { throw RepositoryError.category(error) }
            let record = try Self.categoryRecord(id, in: context)
            record.setValue(false, forKey: "isArchived")
            record.setValue(date, forKey: "modifiedAt")
        }
    }

    // MARK: - Cards (requirement 8)

    func cards() async throws -> [CardSnapshot] {
        try await run { context in try Self.loadCards(context) }
    }

    @discardableResult
    func addCard(walletName: String, displayName: String? = nil, colorToken: String = "blue", at date: Date = Date()) async throws -> CardSnapshot {
        try await run { context in
            let registry = CardRegistry(cards: try Self.loadCards(context))
            let id = UUID()
            switch registry.adding(walletName: walletName, displayName: displayName, colorToken: colorToken, id: id) {
            case .failure(let error): throw RepositoryError.card(error)
            case .success(let updated):
                guard let created = updated.card(id: id) else { throw RepositoryError.notFound }
                RecordMapping.insert(created, in: context, now: date)
                return created
            }
        }
    }

    /// Changes only the display name; the Wallet name used for matching never changes (8.4).
    func renameCard(id: UUID, displayName: String, at date: Date = Date()) async throws {
        try await run { context in
            let record = try Self.cardRecord(id, in: context)
            record.setValue(displayName, forKey: "displayName")
            record.setValue(date, forKey: "modifiedAt")
        }
    }

    func recolorCard(id: UUID, colorToken: String, at date: Date = Date()) async throws {
        try await run { context in
            let record = try Self.cardRecord(id, in: context)
            record.setValue(colorToken, forKey: "colorToken")
            record.setValue(date, forKey: "modifiedAt")
        }
    }

    // MARK: - Quick sets (requirements 3 and 4)

    func quickSets() async throws -> QuickSetState {
        try await run { context in try Self.loadQuickSets(context) }
    }

    /// Applies one command through `QuickSetPolicy`; a rejected command changes nothing.
    @discardableResult
    func applyQuickSet(_ command: QuickSetCommand, at date: Date = Date()) async throws -> QuickSetState {
        try await run { context in
            let library = CategoryLibrary(categories: try Self.loadCategories(context))
            let state = try Self.loadQuickSets(context)
            switch QuickSetPolicy().apply(command, to: state, activeCategoryIDs: library.activeCategoryIDs) {
            case .failure(let error): throw RepositoryError.quickSet(error)
            case .success(let next):
                try Self.persist(next, in: context, now: date)
                return next
            }
        }
    }

    // MARK: - Loading

    private static func loadCategories(_ context: NSManagedObjectContext) throws -> [CategorySnapshot] {
        try StoreFetch.all(Entity.category, in: context, sortedBy: [
            NSSortDescriptor(key: "createdAt", ascending: true), NSSortDescriptor(key: "name", ascending: true),
        ]).compactMap(RecordMapping.category(from:))
    }

    private static func loadCards(_ context: NSManagedObjectContext) throws -> [CardSnapshot] {
        try StoreFetch.all(Entity.card, in: context, sortedBy: [NSSortDescriptor(key: "createdAt", ascending: true)])
            .compactMap(RecordMapping.card(from:))
    }

    private static func categoryRecord(_ id: UUID, in context: NSManagedObjectContext) throws -> NSManagedObject {
        guard let record = try StoreFetch.first(Entity.category, in: context, where: NSPredicate(format: "id == %@", id as CVarArg)) else {
            throw RepositoryError.notFound
        }
        return record
    }

    private static func cardRecord(_ id: UUID, in context: NSManagedObjectContext) throws -> NSManagedObject {
        guard let record = try StoreFetch.first(Entity.card, in: context, where: NSPredicate(format: "id == %@", id as CVarArg)) else {
            throw RepositoryError.notFound
        }
        return record
    }

    static func loadQuickSets(_ context: NSManagedObjectContext) throws -> QuickSetState {
        let sets = try StoreFetch.all(Entity.quickSet, in: context)
        let entries = try StoreFetch.all(Entity.quickSetEntry, in: context, sortedBy: [NSSortDescriptor(key: "position", ascending: true)])
        var idsBySet: [UUID: [UUID]] = [:]
        for entry in entries {
            if let setID = entry.uuid("setID"), let categoryID = entry.uuid("categoryID") { idsBySet[setID, default: []].append(categoryID) }
        }
        var state = QuickSetState(defaultCategoryIDs: [])
        for set in sets {
            guard let id = set.uuid("id") else { continue }
            if let cardID = set.uuid("cardID") {
                state.cardCategoryIDs[cardID] = idsBySet[id] ?? []
            } else {
                state.defaultCategoryIDs = idsBySet[id] ?? []
            }
        }
        return state
    }

    /// Writes a state back: the default set, one set per card override, entries in order.
    static func persist(_ state: QuickSetState, in context: NSManagedObjectContext, now: Date) throws {
        let sets = try StoreFetch.all(Entity.quickSet, in: context)
        for entry in try StoreFetch.all(Entity.quickSetEntry, in: context) { context.delete(entry) }

        var recordByCard: [UUID?: NSManagedObject] = [:]
        for set in sets { recordByCard[set.uuid("cardID")] = set }

        // Card sets that no longer exist in the state are removed.
        for (cardID, record) in recordByCard {
            if let cardID, state.cardCategoryIDs[cardID] == nil { context.delete(record); recordByCard[cardID] = nil }
        }

        func setID(for cardID: UUID?) -> UUID {
            if let existing = recordByCard[cardID]?.uuid("id") { return existing }
            let id = cardID == nil ? StoreRepair.defaultQuickSetID : UUID()
            recordByCard[cardID] = StoreFetch.insert(Entity.quickSet, in: context, values: [
                "id": id, "cardID": cardID, "createdAt": now, "modifiedAt": now,
            ])
            return id
        }
        func write(_ categoryIDs: [UUID], to setID: UUID) {
            for (position, categoryID) in categoryIDs.enumerated() {
                _ = StoreFetch.insert(Entity.quickSetEntry, in: context, values: [
                    "id": UUID(), "setID": setID, "categoryID": categoryID,
                    "position": NSNumber(value: Int32(position)), "modifiedAt": now,
                ])
            }
        }

        write(state.defaultCategoryIDs, to: setID(for: nil))
        for (cardID, ids) in state.cardCategoryIDs { write(ids, to: setID(for: cardID)) }
    }
}

// MARK: - Change notifications (requirement 12.7)

extension CoreDataRepository {
    /// Emits after any save to this store, so screens can reload without restarting the app.
    /// A burst of saves while a screen is busy leaves one pending event: a reload that starts after
    /// the last save already sees all of them.
    func changes() -> AsyncStream<Void> {
        let coordinator = controller.container.persistentStoreCoordinator
        return AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let token = ObserverToken(NotificationCenter.default.addObserver(
                forName: .NSManagedObjectContextDidSave, object: nil, queue: nil
            ) { notification in
                guard let context = notification.object as? NSManagedObjectContext,
                      context.persistentStoreCoordinator === coordinator else { return }
                continuation.yield()
            })
            continuation.onTermination = { _ in NotificationCenter.default.removeObserver(token.value) }
        }
    }
}

/// Lets a notification-center token cross a concurrency boundary; it is only ever used to unregister.
private final class ObserverToken: @unchecked Sendable {
    let value: NSObjectProtocol
    init(_ value: NSObjectProtocol) { self.value = value }
}
