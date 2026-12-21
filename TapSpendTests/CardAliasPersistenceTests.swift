import CoreData
import ExpenseCore
import Foundation
import Testing
@testable import TapSpend
private typealias Entity = PersistenceModel.Entity
private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
private let mergeTime = t0.addingTimeInterval(10_000)
private let tech = CategoryCatalog.category(forKey: "tech")!.id
private let food = CategoryCatalog.category(forKey: "food")!.id
private func capture(_ fixture: CategoryFixture, card: String, at seconds: Double = 0) async throws -> CaptureReceipt {
    try await fixture.repository.capture(
        CapturedPaymentInput(amount: "10.00", merchant: "Lidl", cardName: card),
        at: t0.addingTimeInterval(seconds), defaultCurrency: .eur)
}
/// Everything a card merge can touch, read straight from the store.
private struct StoreImage: Equatable, Sendable {
    let cards: [CardSnapshot]
    let expenses: Set<ExpenseSnapshot>
    let quickSets: QuickSetState
    let aliasOwners: Set<String>
    let quickSetEntryCount: Int
    static func read(_ fixture: CategoryFixture) async throws -> StoreImage {
        try await TestStore.perform(fixture.controller) { context in
            let cards = try CoreDataRepository.loadCards(context)
            let expenses = try StoreFetch.all(Entity.expense, in: context).compactMap(RecordMapping.expense(from:))
            let quickSets = try CoreDataRepository.loadQuickSets(context)
            let aliases = try StoreFetch.all(Entity.cardAlias, in: context)
            let entryCount = try StoreFetch.count(Entity.quickSetEntry, in: context)
            return StoreImage(
                cards: cards, expenses: Set(expenses), quickSets: quickSets,
                aliasOwners: Set(aliases.map { "\($0.uuid("cardID")?.uuidString ?? "-")|\($0.string("normalizedWalletName") ?? "-")" }),
                quickSetEntryCount: entryCount)
        }
    }
}
private func aliasCount(_ fixture: CategoryFixture) async throws -> Int {
    try await TestStore.perform(fixture.controller) { context in try StoreFetch.count(Entity.cardAlias, in: context) }
}
@Suite("Card alias storage")
struct CardAliasStorageTests {
    @Test func theCurrentModelAddsAUniqueAliasRecordAndVersion1StaysReadable() throws {
        let v1 = PersistenceModel.makeModel(version: .v1)
        let v2 = PersistenceModel.makeModel()
        #expect(v1.entitiesByName[Entity.cardAlias] == nil)
        #expect(Set(v2.entitiesByName.keys) == Set(v1.entitiesByName.keys).union([Entity.cardAlias]))
        let alias = try #require(v2.entitiesByName[Entity.cardAlias])
        #expect(Set(alias.attributesByName.keys) == ["id", "cardID", "walletName", "normalizedWalletName", "createdAt"])
        #expect(alias.uniquenessConstraints.compactMap { $0 as? [String] }.contains(["normalizedWalletName"]))
        #expect(v1.entitiesByName[Entity.card]?.versionHash == v2.entitiesByName[Entity.card]?.versionHash)
    }
    @Test func aNewWalletNameCreatesTheCardAndItsFirstAliasTogether() async throws {
        let f = try await CategoryFixture.make(); defer { f.destroy() }
        let receipt = try await capture(f, card: "  UBB   Visa ")
        let card = try #require(try await f.repository.cards().first)
        #expect(receipt.registeredNewCard && receipt.expense.cardID == card.id)
        #expect(card.aliases == [CardAlias(walletName: "UBB Visa")])
        #expect(try await aliasCount(f) == 1)
    }
    @Test func theStoredAliasKeyIsUniqueAcrossCards() async throws {
        let f = try await CategoryFixture.make(); defer { f.destroy() }
        _ = try await capture(f, card: "UBB Visa")
        let before = try await StoreImage.read(f)
        // The command contexts resolve a clash by merging; a context that reports it shows the constraint.
        let rejected = try await TestStore.perform(f.controller) { context in
            context.mergePolicy = NSMergePolicy.error
            RecordMapping.insert(CardAlias(walletName: "ubb VISA"), for: UUID(), in: context, now: mergeTime)
            do { try context.save(); return false } catch { return true }
        }
        #expect(rejected)
        #expect(try await StoreImage.read(f) == before)
    }
    @Test func theAliasesOfACardComeInCreationOrderWithTheCreatingNameFirst() async throws {
        let f = try await CategoryFixture.make(); defer { f.destroy() }
        let card = CardSnapshot(walletName: "Main")
        let names = ["Zeta", "Alpha", "Main", "Beta"]
        // The card's own name is stored last, yet it must still read first.
        try await TestStore.perform(f.controller) { context in
            RecordMapping.insert(card, in: context, now: t0.addingTimeInterval(100))
            for (offset, name) in names.enumerated() where name != "Main" {
                RecordMapping.insert(CardAlias(walletName: name), for: card.id, in: context, now: t0.addingTimeInterval(Double(offset)))
            }
            try context.save()
        }
        let stored = try #require(try await f.repository.cards().first)
        #expect(stored.aliases.map(\.walletName) == ["Main", "Zeta", "Alpha", "Beta"])
        #expect(try await f.repository.cards().first?.aliases == stored.aliases)
    }
}
@Suite("Card alias migration")
struct CardAliasMigrationTests {
    private func makeDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("tapspend-migration-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }
    @Test func aVersion1StoreFileOpensWithAllItsDataAndOneAliasPerCard() async throws {
        let directory = try makeDirectory(); defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("TapSpend.sqlite")
        let ubb = CardSnapshot(walletName: "UBB Visa", colorToken: "green")
        let dsk = CardSnapshot(walletName: "DSK Mastercard", displayName: "DSK")
        let expenses = (0..<4).map { index in
            ExpenseSnapshot(
                money: Money(amount: Decimal(10 + index), currency: .eur), merchant: "Shop \(index)",
                paymentDate: t0.addingTimeInterval(Double(index) * 60), source: .automated,
                cardID: index.isMultiple(of: 2) ? ubb.id : dsk.id)
        }
        try LegacyStoreV1.write(at: url, cards: [ubb, dsk], expenses: expenses, now: t0)
        let metadata = try NSPersistentStoreCoordinator.metadataForPersistentStore(ofType: NSSQLiteStoreType, at: url)
        #expect(!PersistenceModel.makeModel().isConfiguration(withName: nil, compatibleWithStoreMetadata: metadata))
        let preferences = TestStore.isolatedPreferences()
        let controller = PersistenceController(storeURL: url)
        try await controller.load(preferences: preferences)
        let repository = CoreDataRepository(controller: controller, preferences: preferences)
        let cards = try await repository.cards()
        #expect(Set(cards.map(\.id)) == [ubb.id, dsk.id])
        #expect(cards.allSatisfy { $0.aliases.count == 1 })
        #expect(Set(cards.map(\.aliases)) == [[CardAlias(walletName: "UBB Visa")], [CardAlias(walletName: "DSK Mastercard")]])
        #expect(cards.first { $0.id == dsk.id }?.displayName == "DSK")
        #expect(Set(try await repository.query(ExpenseQuery())) == Set(expenses))
        // The migrated store matches through the backfilled aliases rather than creating duplicates.
        let receipt = try await repository.capture(
            CapturedPaymentInput(amount: "5.00", cardName: "ubb visa"), at: t0.addingTimeInterval(900), defaultCurrency: .eur)
        #expect(receipt.expense.cardID == ubb.id && !receipt.registeredNewCard)
        #expect(try await repository.cards().count == 2)
    }
    @Test func theBackfillAddsOneAliasPerCardWithoutOneAndNeverTwice() async throws {
        let controller = try await TestStore.make(); defer { TestStore.destroy(controller) }
        let counts = try await TestStore.perform(controller) { context in
            _ = StoreFetch.insert(Entity.card, in: context, values: [
                "id": UUID(), "walletName": "Old Card", "normalizedWalletName": "old card", "displayName": "Old Card",
                "colorToken": "blue", "createdAt": t0, "modifiedAt": t0,
            ])
            try context.save()
            let first = try StoreRepair.run(in: context, now: mergeTime)
            let second = try StoreRepair.run(in: context, now: mergeTime)
            return [first.backfilledAliases, second.backfilledAliases, try StoreFetch.count(Entity.cardAlias, in: context)]
        }
        #expect(counts == [1, 0, 1])
    }
    @Test func anAliasOfAMissingCardIsRemovedByTheRepair() async throws {
        let controller = try await TestStore.make(); defer { TestStore.destroy(controller) }
        let removed = try await TestStore.perform(controller) { context in
            RecordMapping.insert(CardAlias(walletName: "Ghost"), for: UUID(), in: context, now: t0)
            try context.save()
            let report = try StoreRepair.run(in: context, now: mergeTime)
            return [report.removedOrphanAliases, try StoreFetch.count(Entity.cardAlias, in: context)]
        }
        #expect(removed == [1, 0])
    }
}
@Suite("Card merge")
struct CardMergeTests {
    /// Two cards, "UBB Visa" (A) with one payment and "Revolut" (B) with two.
    private func twoCards(_ f: CategoryFixture) async throws -> (a: CardSnapshot, b: CardSnapshot) {
        _ = try await capture(f, card: "UBB Visa", at: 0)
        _ = try await capture(f, card: "Revolut", at: 60)
        _ = try await capture(f, card: "revolut", at: 120)
        let cards = try await f.repository.cards()
        return (try #require(cards.first { $0.walletName == "UBB Visa" }), try #require(cards.first { $0.walletName == "Revolut" }))
    }
    @Test func mergingMovesPaymentsAndAliasesAndDeletesTheSource() async throws {
        let f = try await CategoryFixture.make(); defer { f.destroy() }
        let (a, b) = try await twoCards(f)
        try await f.repository.mergeCard(b.id, into: a.id, at: mergeTime)
        let cards = try await f.repository.cards()
        #expect(cards.map(\.id) == [a.id])
        #expect(cards.first?.aliases.map(\.walletName) == ["UBB Visa", "Revolut"])
        #expect(cards.first?.displayName == a.displayName && cards.first?.colorToken == a.colorToken)
        let expenses = try await f.repository.query(ExpenseQuery())
        #expect(expenses.count == 3 && expenses.allSatisfy { $0.cardID == a.id })
        #expect(expenses.filter { $0.modifiedAt == mergeTime }.count == 2)
        #expect(try await f.repository.query(ExpenseQuery(cardID: b.id)).isEmpty)
        #expect(try await aliasCount(f) == 2)
    }
    @Test func aPaymentWithAnyAliasOfTheMergedCardsFindsTheTarget() async throws {
        let f = try await CategoryFixture.make(); defer { f.destroy() }
        let (a, b) = try await twoCards(f)
        try await f.repository.mergeCard(b.id, into: a.id, at: mergeTime)
        for name in ["REVOLUT", " ubb  visa "] {
            let receipt = try await capture(f, card: name, at: 1_000)
            #expect(receipt.expense.cardID == a.id && !receipt.registeredNewCard, "\(name)")
        }
        #expect(try await f.repository.cards().count == 1)
    }
    @Test func theSourceQuickSetMovesToATargetWithoutOne() async throws {
        let f = try await CategoryFixture.make(); defer { f.destroy() }
        let (a, b) = try await twoCards(f)
        try await f.repository.applyQuickSet(.add(categoryID: tech, to: .card(b.id)))
        try await f.repository.mergeCard(b.id, into: a.id, at: mergeTime)
        let state = try await f.repository.quickSets()
        #expect(state.cardCategoryIDs == [a.id: [tech]])
    }
    @Test func theSourceQuickSetIsDroppedWhenTheTargetAlreadyHasOne() async throws {
        let f = try await CategoryFixture.make(); defer { f.destroy() }
        let (a, b) = try await twoCards(f)
        try await f.repository.applyQuickSet(.add(categoryID: food, to: .card(a.id)))
        try await f.repository.applyQuickSet(.add(categoryID: tech, to: .card(b.id)))
        let entriesBefore = try await StoreImage.read(f).quickSetEntryCount
        try await f.repository.mergeCard(b.id, into: a.id, at: mergeTime)
        let after = try await StoreImage.read(f)
        #expect(after.quickSets.cardCategoryIDs == [a.id: [food]])
        #expect(after.quickSetEntryCount == entriesBefore - 1)
    }
    @Test func mergingACardIntoItselfOrAnUnknownCardChangesNothing() async throws {
        let f = try await CategoryFixture.make(); defer { f.destroy() }
        let (a, _) = try await twoCards(f)
        let before = try await StoreImage.read(f)
        await #expect(throws: RepositoryError.card(.sameCard)) { try await f.repository.mergeCard(a.id, into: a.id) }
        await #expect(throws: RepositoryError.card(.unknownCard)) { try await f.repository.mergeCard(UUID(), into: a.id) }
        await #expect(throws: RepositoryError.card(.unknownCard)) { try await f.repository.mergeCard(a.id, into: UUID()) }
        #expect(try await StoreImage.read(f) == before)
    }
    @Test func aSaveThatFailsAfterTheMergeWasStagedLeavesTheStoreUnchanged() async throws {
        let f = try await CategoryFixture.make(); defer { f.destroy() }
        let (a, b) = try await twoCards(f)
        try await f.repository.applyQuickSet(.add(categoryID: tech, to: .card(b.id)))
        let before = try await StoreImage.read(f)
        // Stage the whole merge, then add a second owner of A's Wallet name: the unique key rejects the save.
        let failed = try await TestStore.perform(f.controller) { context in
            context.mergePolicy = NSMergePolicy.error
            try CoreDataRepository.applyMerge(of: b.id, into: a.id, in: context, at: mergeTime)
            RecordMapping.insert(CardAlias(walletName: "ubb visa"), for: a.id, in: context, now: mergeTime)
            do { try context.save(); return false } catch { return true }
        }
        #expect(failed)
        #expect(try await StoreImage.read(f) == before)
        #expect(try await f.repository.query(ExpenseQuery(cardID: b.id)).count == 2)
    }
    @Test(.timeLimit(.minutes(1)))
    func aMergeSignalsTheChangeStream() async throws {
        let f = try await CategoryFixture.make(); defer { f.destroy() }
        let (a, b) = try await twoCards(f)
        var changes = f.repository.changes().makeAsyncIterator()
        try await f.repository.mergeCard(b.id, into: a.id, at: mergeTime)
        #expect(await changes.next() != nil)
    }
    @MainActor
    @Test(.timeLimit(.minutes(1)))
    func theCardListFollowsAMerge() async throws {
        let f = try await CategoryFixture.make(); defer { f.destroy() }
        let (a, b) = try await twoCards(f)
        let model = CardListModel(store: f.repository)
        try await observing({ await model.observe() }, during: {
            #expect(await eventually { model.cards.count == 2 })
            try await f.repository.mergeCard(b.id, into: a.id, at: mergeTime)
            #expect(await eventually { model.cards.map(\.id) == [a.id] })
        })
    }
}
