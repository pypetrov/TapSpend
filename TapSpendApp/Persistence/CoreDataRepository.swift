import CoreData
import ExpenseCore
import Foundation

/// Everything the app does with expenses. Each call is a single transaction: it either fully
/// happens or leaves the store untouched. Results are immutable `ExpenseCore` values.
protocol ExpenseRepository: Sendable {
    /// Stores a payment reported by the Shortcuts automation as a pending expense (requirement 6).
    func capture(_ input: CapturedPaymentInput, at date: Date, defaultCurrency: CurrencyCode) async throws -> CaptureReceipt
    func expense(id: UUID) async throws -> ExpenseSnapshot?
    func query(_ query: ExpenseQuery) async throws -> [ExpenseSnapshot]
    /// Pending payments, oldest first (requirement 11.2).
    func pending() async throws -> [ExpenseSnapshot]
    /// The newest payments by payment date, at most `limit` of them, for Home's recent list (requirement 27.6).
    func recent(limit: Int) async throws -> [ExpenseSnapshot]
    func saveManual(_ draft: ExpenseDraft, at date: Date) async throws -> ExpenseSnapshot
    func update(_ draft: ExpenseDraft, at date: Date) async throws -> ExpenseSnapshot
    func assign(categoryID: UUID, to expenseID: UUID, at date: Date) async throws
    /// Fills in a detail the capture could not provide, without touching anything else (requirements 10.2, 10.3, 10.15).
    func apply(_ edit: PendingPaymentEdit, to expenseID: UUID, at date: Date) async throws
    func delete(id: UUID) async throws
    /// Deletes a payment and returns exactly what was stored, so Undo can bring it back.
    func discard(id: UUID) async throws -> ExpenseSnapshot
    /// Re-inserts a discarded payment with the same identifier and every original value.
    func restore(_ snapshot: ExpenseSnapshot) async throws
}

extension ExpenseRepository {
    /// Reads everything and keeps the newest; the real repository overrides this with a limited fetch.
    func recent(limit: Int) async throws -> [ExpenseSnapshot] {
        Array(try await query(ExpenseQuery()).prefix(max(0, limit)))
    }
}

final class CoreDataRepository: ExpenseRepository, @unchecked Sendable {
    let controller: PersistenceController
    private let preferences: AppPreferences

    init(controller: PersistenceController, preferences: AppPreferences) {
        self.controller = controller
        self.preferences = preferences
    }

    // MARK: - Running a command

    /// Runs `work` on a private context and saves once at the end. If `work` throws, nothing is saved.
    func run<T: Sendable>(_ work: @escaping @Sendable (NSManagedObjectContext) throws -> T) async throws -> T {
        let context = controller.newCommandContext()
        return try await context.perform {
            let result = try work(context)
            if context.hasChanges { try context.save() }
            return result
        }
    }

    private typealias Entity = PersistenceModel.Entity

    private static func byID(_ id: UUID) -> NSPredicate { NSPredicate(format: "id == %@", id as CVarArg) }

    /// Trimmed text, or nil if nothing is left.
    static func cleaned(_ text: String?) -> String? {
        guard let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { return nil }
        return trimmed
    }

    // MARK: - Capture (requirement 6)

    func capture(_ input: CapturedPaymentInput, at date: Date, defaultCurrency: CurrencyCode) async throws -> CaptureReceipt {
        let receipt = try await run { context in
            // Amount: keep the parsed value, or the raw text when it cannot be read (6.4, 6.5).
            var money: Money?
            var rawAmountText: String?
            if let text = Self.cleaned(input.amount) {
                switch AmountParser().parse(text, defaultCurrency: defaultCurrency) {
                case .success(let parsed): money = parsed
                case .failure: rawAmountText = text
                }
            }

            // Card: link to the card owning an alias that matches, or register a new card with its
            // first alias in this same transaction (6.6, 8.1, 8.2, 24.1, 24.3).
            var cardID: UUID?
            var registeredNewCard = false
            if let cardName = input.cardName {
                let cards = try Self.loadCards(context)
                if let resolved = CardRegistry(cards: cards).resolving(walletName: cardName) {
                    cardID = resolved.card.id
                    if !cards.contains(where: { $0.id == resolved.card.id }) {
                        RecordMapping.insert(resolved.card, in: context, now: date)
                        registeredNewCard = true
                    }
                }
            }

            var expense = ExpenseSnapshot(
                money: money, rawAmountText: rawAmountText,
                merchant: Self.cleaned(input.merchant), walletLabel: Self.cleaned(input.walletLabel),
                paymentDate: date, createdAt: date, modifiedAt: date,
                source: .automated, cardID: cardID
            )

            // A possible duplicate of a payment captured in the preceding minute (6.8).
            let window = NSPredicate(
                format: "paymentDate >= %@ AND paymentDate <= %@",
                date.addingTimeInterval(-DuplicateDetector.window) as NSDate, date as NSDate
            )
            let recent = try StoreFetch.all(Entity.expense, in: context, where: window).compactMap(RecordMapping.expense(from:))
            expense.isPossibleDuplicate = DuplicateDetector().isPossibleDuplicate(expense, among: recent)

            let record = NSEntityDescription.insertNewObject(forEntityName: Entity.expense, into: context)
            RecordMapping.write(expense, to: record)
            let completeness = CaptureCompleteness.classify(
                amount: input.amount, merchant: input.merchant, cardName: input.cardName)
            return CaptureReceipt(expense: expense, registeredNewCard: registeredNewCard, completeness: completeness)
        }
        // After the save: Settings shows when the automation last worked (5.5) and Home warns when
        // that capture was empty (23.2). Time and flag are written together.
        preferences.recordAutomatedCapture(at: date, completeness: receipt.completeness)
        return receipt
    }

    // MARK: - Reading

    func expense(id: UUID) async throws -> ExpenseSnapshot? {
        try await run { context in
            try StoreFetch.first(Entity.expense, in: context, where: Self.byID(id)).flatMap(RecordMapping.expense(from:))
        }
    }

    func query(_ query: ExpenseQuery) async throws -> [ExpenseSnapshot] {
        try await run { context in
            var predicates: [NSPredicate] = []
            if let interval = query.interval {
                predicates.append(NSPredicate(format: "paymentDate >= %@ AND paymentDate < %@",
                                              interval.start as NSDate, interval.end as NSDate))
            }
            if let cardID = query.cardID { predicates.append(NSPredicate(format: "cardID == %@", cardID as CVarArg)) }
            if let categoryID = query.categoryID { predicates.append(NSPredicate(format: "categoryID == %@", categoryID as CVarArg)) }
            if query.pendingOnly { predicates.append(NSPredicate(format: "categoryID == nil")) }
            let predicate = predicates.isEmpty ? nil : NSCompoundPredicate(andPredicateWithSubpredicates: predicates)
            return try StoreFetch.all(Entity.expense, in: context, where: predicate,
                                      sortedBy: [NSSortDescriptor(key: "paymentDate", ascending: false)])
                .compactMap(RecordMapping.expense(from:))
        }
    }

    /// One fetch limited by the database, newest payment first, using the payment-date index.
    func recent(limit: Int) async throws -> [ExpenseSnapshot] {
        guard limit > 0 else { return [] }
        return try await run { context in
            let request = NSFetchRequest<NSManagedObject>(entityName: Entity.expense)
            request.sortDescriptors = [
                NSSortDescriptor(key: "paymentDate", ascending: false), NSSortDescriptor(key: "createdAt", ascending: false),
            ]
            request.fetchLimit = limit
            return try context.fetch(request).compactMap(RecordMapping.expense(from:))
        }
    }

    func pending() async throws -> [ExpenseSnapshot] {
        PendingSorter.sorted(try await query(ExpenseQuery(pendingOnly: true)))
    }

    // MARK: - Manual entry and editing (requirement 12)

    func saveManual(_ draft: ExpenseDraft, at date: Date) async throws -> ExpenseSnapshot {
        guard let money = draft.money, money.amount > 0 else { throw RepositoryError.invalidAmount }
        guard let categoryID = draft.categoryID else { throw RepositoryError.categoryRequired }
        return try await run { context in
            try Self.requireActiveCategory(categoryID, in: context)
            let expense = ExpenseSnapshot(
                money: money, merchant: Self.cleaned(draft.merchant),
                paymentDate: draft.paymentDate, createdAt: date, modifiedAt: date,
                // A manual expense is filed the moment it is saved, so it informs later suggestions.
                categorizedAt: date, source: .manual,
                cardID: draft.cardID, categoryID: categoryID, note: Self.cleaned(draft.note)
            )
            let record = NSEntityDescription.insertNewObject(forEntityName: Entity.expense, into: context)
            RecordMapping.write(expense, to: record)
            return expense
        }
    }

    func update(_ draft: ExpenseDraft, at date: Date) async throws -> ExpenseSnapshot {
        guard let id = draft.id else { throw RepositoryError.notFound }
        guard let money = draft.money, money.amount > 0 else { throw RepositoryError.invalidAmount }
        return try await run { context in
            guard let record = try StoreFetch.first(Entity.expense, in: context, where: Self.byID(id)),
                  var expense = RecordMapping.expense(from: record) else { throw RepositoryError.notFound }

            // A manual expense must always have a category; an automated one may still be pending.
            if expense.source == .manual && draft.categoryID == nil { throw RepositoryError.categoryRequired }
            if let categoryID = draft.categoryID { try Self.requireActiveCategory(categoryID, in: context, unless: expense.categoryID) }

            expense.money = money
            expense.rawAmountText = nil
            expense.merchant = Self.cleaned(draft.merchant)
            expense.normalizedMerchant = expense.merchant.map(TextNormalizer.walletOrMerchant)
            expense.cardID = draft.cardID
            expense.paymentDate = draft.paymentDate
            expense.note = Self.cleaned(draft.note)
            if draft.categoryID != expense.categoryID {
                expense.categoryID = draft.categoryID
                expense.categorizedAt = draft.categoryID == nil ? nil : date
            }
            expense.modifiedAt = date
            RecordMapping.write(expense, to: record)
            return expense
        }
    }

    func assign(categoryID: UUID, to expenseID: UUID, at date: Date) async throws {
        try await run { context in
            guard let record = try StoreFetch.first(Entity.expense, in: context, where: Self.byID(expenseID)) else {
                throw RepositoryError.notFound
            }
            try Self.requireActiveCategory(categoryID, in: context)
            record.setValue(categoryID, forKey: "categoryID")
            record.setValue(date, forKey: "categorizedAt")
            record.setValue(date, forKey: "modifiedAt")
        }
    }

    func apply(_ edit: PendingPaymentEdit, to expenseID: UUID, at date: Date) async throws {
        try await run { context in
            guard let record = try StoreFetch.first(Entity.expense, in: context, where: Self.byID(expenseID)),
                  var expense = RecordMapping.expense(from: record) else { throw RepositoryError.notFound }
            switch edit {
            case .amount(let money):
                guard money.amount > 0 else { throw RepositoryError.invalidAmount }
                expense.money = money
                // The text that could not be read is replaced by the amount the user entered.
                expense.rawAmountText = nil
            case .card(let cardID):
                guard try StoreFetch.first(Entity.card, in: context, where: Self.byID(cardID)) != nil else {
                    throw RepositoryError.notFound
                }
                expense.cardID = cardID
            }
            expense.modifiedAt = date
            RecordMapping.write(expense, to: record)
        }
    }
    /// An archived category may stay on an expense that already uses it, but cannot be newly chosen.
    private static func requireActiveCategory(_ id: UUID, in context: NSManagedObjectContext, unless current: UUID? = nil) throws {
        if id == current { return }
        guard let category = try StoreFetch.first(Entity.category, in: context, where: byID(id)) else {
            throw RepositoryError.categoryNotActive
        }
        if category.bool("isArchived") { throw RepositoryError.categoryNotActive }
    }

    // MARK: - Deleting, discarding and restoring

    func delete(id: UUID) async throws {
        try await run { context in
            guard let record = try StoreFetch.first(Entity.expense, in: context, where: Self.byID(id)) else {
                throw RepositoryError.notFound
            }
            context.delete(record)
        }
    }

    func discard(id: UUID) async throws -> ExpenseSnapshot {
        try await run { context in
            guard let record = try StoreFetch.first(Entity.expense, in: context, where: Self.byID(id)),
                  let snapshot = RecordMapping.expense(from: record) else { throw RepositoryError.notFound }
            context.delete(record)
            return snapshot
        }
    }

    func restore(_ snapshot: ExpenseSnapshot) async throws {
        try await run { context in
            if try StoreFetch.first(Entity.expense, in: context, where: Self.byID(snapshot.id)) != nil {
                throw RepositoryError.alreadyExists
            }
            let record = NSEntityDescription.insertNewObject(forEntityName: Entity.expense, into: context)
            RecordMapping.write(snapshot, to: record)
        }
    }
}
