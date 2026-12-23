import ExpenseCore
import Foundation
import Testing
@testable import TapSpend

/// Requirements 2.6 and 12.7 for the Overview filters: the card and category options follow the
/// store, and archived categories stay selectable because past expenses keep them.
@MainActor
@Suite("Overview filter options")
struct OverviewFilterOptionsTests {
    private func withModel(_ body: (OverviewFilterModel, CategoryFixture) async throws -> Void) async throws {
        let fixture = try await CategoryFixture.make()
        defer { fixture.destroy() }
        let model = OverviewFilterModel(store: fixture.repository)
        try await observing({ await model.observe() }, during: { try await body(model, fixture) })
    }

    @Test func listsTheSeededCategoriesAndNoCardsOnANewInstall() async throws {
        try await withModel { model, _ in
            #expect(await eventually { !model.activeCategories.isEmpty })
            #expect(model.cards.isEmpty)
            #expect(model.archivedCategories.isEmpty)
        }
    }

    @Test func aCardRegisteredWhileTheOverviewIsOpenAppears() async throws {
        try await withModel { model, fixture in
            #expect(await eventually { !model.activeCategories.isEmpty })
            let card = try await fixture.repository.seedCard(walletName: "Revolut Visa", displayName: nil, colorToken: "blue", at: Date())
            #expect(await eventually { model.cards.map(\.id) == [card.id] })
            model.selectCard(card.id)
            #expect(model.selectedCard?.id == card.id)
        }
    }

    @Test func cardsAreListedByDisplayName() async throws {
        try await withModel { model, fixture in
            _ = try await fixture.repository.seedCard(walletName: "Zeta", displayName: nil, colorToken: "blue", at: Date())
            _ = try await fixture.repository.seedCard(walletName: "Alpha", displayName: nil, colorToken: "red", at: Date())
            #expect(await eventually { model.cards.count == 2 })
            #expect(model.cards.map(\.displayName) == ["Alpha", "Zeta"])
        }
    }

    @Test func anArchivedCategoryMovesToTheArchivedListAndStaysSelectable() async throws {
        try await withModel { model, fixture in
            let category = try await fixture.repository.addCategory(name: "Filter test archive", symbolName: "tag", colorToken: "pink", at: Date())
            #expect(await eventually { model.activeCategories.contains { $0.id == category.id } })
            try await fixture.repository.archiveCategory(id: category.id, at: Date())
            #expect(await eventually { model.archivedCategories.map(\.id) == [category.id] })
            #expect(!model.activeCategories.contains { $0.id == category.id })
            model.selectCategory(category.id)
            #expect(model.selectedCategory?.id == category.id)
            #expect(model.query.categoryID == category.id)
        }
    }
    /// Requirement 25.16: a filter on something that was deleted goes back to all.
    @Test func aDeletedCardAndACustomCategoryResetTheirFiltersToAll() async throws {
        try await withModel { model, fixture in
            let card = try await fixture.repository.seedCard(walletName: "Filter gone card")
            let category = try await fixture.repository.addCategory(name: "Filter gone category", symbolName: "tag", colorToken: "pink", at: Date())
            #expect(await eventually { model.cards.map(\.id) == [card.id] && model.activeCategories.contains { $0.id == category.id } })
            model.selectCard(card.id)
            model.selectCategory(category.id)
            _ = try await fixture.repository.deleteCard(id: card.id, at: Date())
            #expect(await eventually { model.cardID == nil })
            #expect(model.categoryID == category.id)
            _ = try await fixture.repository.resetAllData(at: Date())
            #expect(await eventually { model.categoryID == nil })
        }
    }
}
