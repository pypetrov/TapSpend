import ExpenseCore
import Foundation
import Testing
@testable import TapSpend

/// Requirements 3.1 to 3.5 and 4.1 to 4.6 through the quick-set editor and overview view models.
@MainActor
@Suite("Quick set editor")
struct QuickSetEditorModelTests {
    private let defaults = CategoryCatalog.suggestedDefaultCategoryIDs

    private func id(_ key: String) -> UUID { CategoryCatalog.category(forKey: key)!.id }

    private func withEditor(
        _ target: (CardSnapshot) -> QuickSetTarget,
        _ body: (QuickSetEditorModel, CategoryFixture, CardSnapshot) async throws -> Void
    ) async throws {
        let fixture = try await CategoryFixture.make()
        defer { fixture.destroy() }
        let card = try await fixture.repository.seedCard(walletName: "UBB Visa")
        let model = QuickSetEditorModel(store: fixture.repository, target: target(card))
        await model.retry()
        #expect(model.phase == .ready)
        try await body(model, fixture, card)
    }

    private func withDefaultEditor(_ body: (QuickSetEditorModel, CategoryFixture) async throws -> Void) async throws {
        try await withEditor({ _ in .defaultSet }) { model, fixture, _ in try await body(model, fixture) }
    }

    private func withCardEditor(_ body: (QuickSetEditorModel, CategoryFixture, CardSnapshot) async throws -> Void) async throws {
        try await withEditor({ .card($0.id) }, body)
    }

    // MARK: - Default set

    @Test func showsTheStoredDefaultSetAndTheRestAsAvailable() async throws {
        try await withDefaultEditor { model, _ in
            #expect(model.selected.map(\.id) == defaults)
            #expect(model.available.count == CategoryCatalog.builtIn.count - defaults.count)
            #expect(!model.isFallingBack && !model.canReset && model.isEditable)
        }
    }

    @Test func addingAndRemovingArePersistedInOrder() async throws {
        try await withDefaultEditor { model, fixture in
            await model.toggle(id("pets"))
            await model.toggle(defaults[1])
            let expected: [UUID] = [defaults[0]] + defaults[2...] + [id("pets")]
            #expect(model.selected.map(\.id) == expected)
            let stored = try await fixture.repository.quickSets()
            #expect(stored.defaultCategoryIDs == expected)
            #expect(model.issue == nil)
        }
    }

    @Test func anEighthCategoryIsRefusedWithAMessageAndTheSetIsUnchanged() async throws {
        try await withDefaultEditor { model, fixture in
            await model.toggle(id("pets"))
            await model.toggle(id("fuel"))
            let full = try await fixture.repository.quickSets().defaultCategoryIDs
            #expect(full.count == 7)
            await model.toggle(id("kids"))
            #expect(model.issue == .quickSetFull)
            #expect(model.issue?.message == "At most 7 categories are allowed.")
            let stored = try await fixture.repository.quickSets()
            #expect(stored.defaultCategoryIDs == full)
            #expect(model.selected.map(\.id) == full)
            // The next successful change clears the message.
            await model.toggle(id("fuel"))
            #expect(model.issue == nil)
        }
    }

    @Test func theLastCategoryCannotBeRemovedAndTheMessageSaysSo() async throws {
        try await withDefaultEditor { model, fixture in
            for removed in defaults.dropFirst() { await model.toggle(removed) }
            #expect(model.issue == nil)
            await model.toggle(defaults[0])
            #expect(model.issue == .quickSetNeedsOne)
            #expect(model.issue?.message == "At least 1 category is required.")
            let stored = try await fixture.repository.quickSets()
            #expect(stored.defaultCategoryIDs == [defaults[0]])
            model.dismissIssue()
            #expect(model.issue == nil)
        }
    }

    @Test func movingRowsPersistsTheNewOrder() async throws {
        try await withDefaultEditor { model, fixture in
            // First row to just before the fourth: [b, c, a, d, e].
            await model.move(from: IndexSet(integer: 0), to: 3)
            let first: [UUID] = [defaults[1], defaults[2], defaults[0], defaults[3], defaults[4]]
            let afterFirst = try await fixture.repository.quickSets()
            #expect(afterFirst.defaultCategoryIDs == first)
            // Last row to the top.
            await model.move(from: IndexSet(integer: 4), to: 0)
            let second: [UUID] = [first[4]] + first[0..<4]
            let afterSecond = try await fixture.repository.quickSets()
            #expect(afterSecond.defaultCategoryIDs == second)
            #expect(model.selected.map(\.id) == second)
            #expect(model.issue == nil)
        }
    }

    @Test func archivedCategoriesAreNeitherShownNorOffered() async throws {
        try await withDefaultEditor { model, fixture in
            try await fixture.repository.archiveCategory(id: id("pets"))
            try await fixture.repository.archiveCategory(id: defaults[0])
            await model.retry()
            #expect(!model.available.contains { $0.id == id("pets") })
            #expect(!model.selected.contains { $0.id == defaults[0] })
            #expect(!model.available.contains { $0.id == defaults[0] })
            await model.toggle(id("pets"))
            #expect(model.issue != nil)
            #expect(!model.selected.contains { $0.id == id("pets") })
        }
    }

    @Test func aStoreThatCannotBeReadShowsTheLoadFailure() async {
        let model = QuickSetEditorModel(store: UnavailableQuickSetStore(), target: .defaultSet)
        await model.retry()
        #expect(model.phase == .loadFailed)
        #expect(!model.isEditable && !model.canContinue)
    }

    // MARK: - Card sets

    @Test func aCardWithoutAnOverrideShowsTheDefaultSetAsAReadOnlyPreview() async throws {
        try await withCardEditor { model, fixture, card in
            #expect(model.isFallingBack && !model.isEditable && !model.canReset)
            #expect(model.selected.map(\.id) == defaults)
            await model.toggle(id("pets"))
            await model.move(from: IndexSet(integer: 0), to: 3)
            let stored = try await fixture.repository.quickSets()
            #expect(stored.cardCategoryIDs[card.id] == nil)
            #expect(model.selected.map(\.id) == defaults)
        }
    }

    @Test func customizingCopiesTheDefaultSetAndEditsOnlyTheCard() async throws {
        try await withCardEditor { model, fixture, card in
            await model.createOverride()
            #expect(!model.isFallingBack && model.isEditable && model.canReset)
            let stored = try await fixture.repository.quickSets()
            #expect(stored.cardCategoryIDs[card.id] == defaults)
            await model.toggle(defaults[0])
            await model.toggle(id("pets"))
            let state = try await fixture.repository.quickSets()
            let expected: [UUID] = Array(defaults.dropFirst()) + [id("pets")]
            #expect(state.cardCategoryIDs[card.id] == expected)
            #expect(state.defaultCategoryIDs == defaults)
        }
    }

    @Test func aCardSetFollowsTheSameLimitsAsTheDefaultSet() async throws {
        try await withCardEditor { model, _, _ in
            await model.createOverride()
            await model.toggle(id("pets"))
            await model.toggle(id("fuel"))
            await model.toggle(id("kids"))
            #expect(model.issue == .quickSetFull)
            for removed in model.selected.map(\.id).dropLast() { await model.toggle(removed) }
            await model.toggle(model.selected[0].id)
            #expect(model.issue == .quickSetNeedsOne)
            #expect(model.selected.count == 1)
        }
    }

    @Test func resettingDeletesTheOverrideAndFallsBackToTheDefault() async throws {
        try await withCardEditor { model, fixture, card in
            await model.createOverride()
            await model.toggle(defaults[0])
            await model.reset()
            #expect(model.isFallingBack && !model.canReset)
            #expect(model.selected.map(\.id) == defaults)
            let state = try await fixture.repository.quickSets()
            #expect(state.cardCategoryIDs[card.id] == nil)
            #expect(state.defaultCategoryIDs == defaults)
        }
    }

    // MARK: - Overview

    @Test func theOverviewShowsEachCardsOwnSetOrTheDefaultItFallsBackTo() async throws {
        let fixture = try await CategoryFixture.make()
        defer { fixture.destroy() }
        let repository = fixture.repository
        let plain = try await repository.seedCard(walletName: "DSK Mastercard")
        let custom = try await repository.seedCard(walletName: "Revolut")
        try await repository.applyQuickSet(.add(categoryID: id("pets"), to: .card(custom.id)))
        let model = QuickSetOverviewModel(store: repository)
        try await observing({ await model.observe() }, during: {
            #expect(await eventually { model.phase == .ready })
            #expect(model.defaultSet?.categories.map(\.id) == defaults)
            let summaries = Dictionary(uniqueKeysWithValues: model.cards.compactMap { summary in
                summary.card.map { ($0.id, summary) }
            })
            #expect(summaries[plain.id]?.usesDefault == true)
            #expect(summaries[plain.id]?.categories.map(\.id) == defaults)
            #expect(summaries[custom.id]?.usesDefault == false)
            #expect(summaries[custom.id]?.categories.map(\.id) == [id("pets")])
            // A reset shows up without reloading the screen.
            try await repository.applyQuickSet(.reset(cardID: custom.id))
            #expect(await eventually { model.cards.first { $0.card?.id == custom.id }?.usesDefault == true })
        })
    }

    @Test func theOverviewShowsTheLoadFailureWhenTheStoreCannotBeRead() async {
        let model = QuickSetOverviewModel(store: UnavailableQuickSetStore())
        await model.retry()
        #expect(model.phase == .loadFailed)
    }
}
