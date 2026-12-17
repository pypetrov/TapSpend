import ExpenseCore
import Foundation
import Testing
@testable import TapSpend

/// Requirements 2.2 to 2.5 through the add and edit form's view model.
@MainActor
@Suite("Category form model")
struct CategoryFormModelTests {
    private func withForm(
        _ mode: (CategoryFixture) -> CategoryFormModel.Mode,
        _ body: (CategoryFormModel, CategoryFixture) async throws -> Void
    ) async throws {
        let fixture = try await CategoryFixture.make()
        defer { fixture.destroy() }
        let model = CategoryFormModel(store: fixture.repository, mode: mode(fixture))
        await model.load()
        try await body(model, fixture)
    }

    private func names(_ fixture: CategoryFixture) async throws -> [String] {
        try await fixture.repository.categories().map(\.name)
    }

    // MARK: Add

    @Test func aNewFormStartsQuietAndNotSavable() async throws {
        try await withForm({ _ in .add }) { model, _ in
            #expect(model.message == nil)
            #expect(!model.canSave)
            #expect(model.symbolName == CategoryPalette.defaultSymbolName)
            #expect(model.colorToken == CategoryPalette.defaultColorToken)
        }
    }

    @Test func aWhitespaceOnlyNameIsRejectedWithAMessage() async throws {
        try await withForm({ _ in .add }) { model, _ in
            model.name = "   "
            #expect(model.message == CategoryIssue.nameEmpty.message)
            #expect(!model.canSave)
        }
    }

    @Test func aNameOverThirtyCharactersIsRejectedWithAMessage() async throws {
        try await withForm({ _ in .add }) { model, _ in
            model.name = String(repeating: "a", count: 31)
            #expect(model.message == "The name can be at most 30 characters.")
            model.name = String(repeating: "a", count: 30)
            #expect(model.message == nil)
            #expect(model.canSave)
        }
    }

    @Test func aNameUsedByAnActiveCategoryIgnoringCaseIsRejected() async throws {
        try await withForm({ _ in .add }) { model, _ in
            model.name = "gRoCeRiEs"
            #expect(model.message == CategoryIssue.nameDuplicate.message)
            #expect(!model.canSave)
        }
    }

    @Test func savingAddsAnActiveCategoryWithTheChosenSymbolAndColor() async throws {
        try await withForm({ _ in .add }) { model, fixture in
            model.name = "  Books "
            model.symbolName = "book"
            model.colorToken = "teal"
            #expect(await model.save())
            let created = try #require(try await fixture.repository.categories().first { $0.name == "Books" })
            #expect(created.isActive && created.builtInKey == nil)
            #expect(created.symbolName == "book" && created.colorToken == "teal")
        }
    }

    @Test func aRejectedFormSavesNothing() async throws {
        try await withForm({ _ in .add }) { model, fixture in
            let before = try await names(fixture)
            model.name = "Food"
            #expect(!(await model.save()))
            #expect(try await names(fixture) == before)
        }
    }

    // MARK: Edit

    @Test func anEditStartsFromTheStoredValuesWithNothingToSave() async throws {
        try await withForm({ .edit($0.builtIn("food")) }) { model, fixture in
            let food = fixture.builtIn("food")
            #expect(model.name == food.name && model.symbolName == food.symbolName && model.colorToken == food.colorToken)
            #expect(model.message == nil)
            #expect(!model.canSave)
        }
    }

    @Test func keepingTheOwnNameWhileChangingTheColorIsAllowed() async throws {
        try await withForm({ .edit($0.builtIn("food")) }) { model, fixture in
            model.colorToken = "purple"
            #expect(model.message == nil)
            #expect(await model.save())
            let stored = try #require(try await fixture.repository.categories().first { $0.id == fixture.builtIn("food").id })
            #expect(stored.name == "Food" && stored.colorToken == "purple")
        }
    }

    @Test func renamingToAnotherActiveCategorysNameIsRejected() async throws {
        try await withForm({ .edit($0.builtIn("food")) }) { model, _ in
            model.name = "COFFEE"
            #expect(model.message == CategoryIssue.nameDuplicate.message)
            #expect(!model.canSave)
        }
    }

    @Test func editingNameSymbolAndColorKeepsTheCategoryIdentity() async throws {
        try await withForm({ .edit($0.builtIn("food")) }) { model, fixture in
            model.name = "Eating out"
            model.symbolName = "star"
            model.colorToken = "pink"
            #expect(await model.save())
            let stored = try #require(try await fixture.repository.categories().first { $0.id == fixture.builtIn("food").id })
            #expect(stored.name == "Eating out" && stored.symbolName == "star" && stored.colorToken == "pink")
            #expect(stored.builtInKey == "food")
        }
    }

    @Test func aNameTakenAfterTheFormOpenedIsReportedWhenSaving() async throws {
        try await withForm({ .edit($0.builtIn("food")) }) { model, fixture in
            model.name = "Eating out"
            try await fixture.repository.addCategory(name: "Eating out", symbolName: "tag", colorToken: "blue")
            #expect(!(await model.save()))
            #expect(model.message == CategoryIssue.nameDuplicate.message)
        }
    }
}
