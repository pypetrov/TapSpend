import ExpenseCore
import Foundation
import Testing
@testable import TapSpend

/// Requirements 2.1, 2.5, 2.6, 2.7, 3.6 and 3.7 through the category list's view model.
@MainActor
@Suite("Category list model")
struct CategoryListModelTests {
    private func withModel(_ body: (CategoryListModel, CategoryFixture) async throws -> Void) async throws {
        let fixture = try await CategoryFixture.make()
        defer { fixture.destroy() }
        let model = CategoryListModel(store: fixture.repository)
        let observing = Task { await model.observe() }
        defer { observing.cancel() }
        #expect(await eventually { model.phase == .ready })
        try await body(model, fixture)
    }

    @Test func listsTheBuiltInCategoriesAndNothingElseOnANewInstall() async throws {
        try await withModel { model, _ in
            #expect(model.builtInActive.count == CategoryCatalog.builtIn.count)
            #expect(model.customActive.isEmpty)
            #expect(model.archived.isEmpty)
        }
    }

    /// Each section is in ascending name order, ignoring case and comparing numbers by value.
    @Test func everySectionIsSortedByNameAscending() async throws {
        try await withModel { model, fixture in
            for name in ["Zebra", "apple", "Item 10", "Mango", "Item 2"] {
                try await fixture.repository.addCategory(name: name, symbolName: "tag", colorToken: "blue")
            }
            for key in ["pets", "fuel", "coffee"] { await model.archive(fixture.builtIn(key).id) }
            #expect(await eventually { model.customActive.count == 5 })
            #expect(model.customActive.map(\.name) == ["apple", "Item 2", "Item 10", "Mango", "Zebra"])
            #expect(model.archived.map(\.name) == ["Coffee", "Fuel", "Pets"])
            let builtIn = model.builtInActive.map(\.name)
            #expect(builtIn.first == "Beauty" && builtIn.last == "Travel")
            #expect(builtIn == builtIn.sorted())
        }
    }
    @Test func aNewCustomCategoryAppearsWithoutReloading() async throws {
        try await withModel { model, fixture in
            try await fixture.repository.addCategory(name: "Books", symbolName: "book", colorToken: "teal")
            #expect(await eventually { model.customActive.map(\.name) == ["Books"] })
        }
    }

    @Test func aRenameShowsInTheListAtOnce() async throws {
        try await withModel { model, fixture in
            let food = fixture.builtIn("food")
            try await fixture.repository.renameCategory(id: food.id, to: "Eating out")
            #expect(await eventually { model.builtInActive.contains { $0.id == food.id && $0.name == "Eating out" } })
            #expect(!model.builtInActive.contains { $0.name == "Food" })
        }
    }

    @Test func aRestyleShowsInTheListAtOnce() async throws {
        try await withModel { model, fixture in
            let food = fixture.builtIn("food")
            try await fixture.repository.restyleCategory(id: food.id, symbolName: "star", colorToken: "pink")
            #expect(await eventually { model.builtInActive.first { $0.id == food.id }?.symbolName == "star" })
            #expect(model.builtInActive.first { $0.id == food.id }?.colorToken == "pink")
        }
    }

    @Test func archivingMovesACategoryToTheArchivedSection() async throws {
        try await withModel { model, fixture in
            let pets = fixture.builtIn("pets")
            await model.archive(pets.id)
            #expect(model.issue == nil)
            #expect(model.archived.map(\.id) == [pets.id])
            #expect(!model.builtInActive.contains { $0.id == pets.id })
        }
    }

    @Test func restoringMovesItBackToTheActiveSection() async throws {
        try await withModel { model, fixture in
            let pets = fixture.builtIn("pets")
            await model.archive(pets.id)
            await model.restore(pets.id)
            #expect(model.issue == nil)
            #expect(model.archived.isEmpty)
            #expect(model.builtInActive.contains { $0.id == pets.id })
        }
    }

    @Test func archivingTheOnlyDefaultQuickCategoryIsRefusedWithAMessage() async throws {
        try await withModel { model, fixture in
            let groceries = fixture.builtIn("groceries")
            try await fixture.makeOnlyDefault(groceries.id)
            await model.archive(groceries.id)
            #expect(model.issue == .cannotArchiveOnlyDefaultCategory)
            #expect(model.issue?.message == "Choose another quick category before archiving this one.")
            #expect(model.builtInActive.contains { $0.id == groceries.id })
            #expect(model.archived.isEmpty)
            model.dismissIssue()
            #expect(model.issue == nil)
        }
    }

    @Test func archivingRemovesTheCategoryFromTheDefaultQuickSet() async throws {
        try await withModel { model, fixture in
            let groceries = fixture.builtIn("groceries")
            await model.archive(groceries.id)
            let stored = try await fixture.repository.quickSets().defaultCategoryIDs
            #expect(!stored.contains(groceries.id))
            #expect(!stored.isEmpty)
        }
    }

    @Test func restoringIsRefusedWhileAnActiveCategoryHasTheSameName() async throws {
        try await withModel { model, fixture in
            let pets = fixture.builtIn("pets")
            await model.archive(pets.id)
            try await fixture.repository.addCategory(name: "pets", symbolName: "tag", colorToken: "blue")
            await model.restore(pets.id)
            #expect(model.issue == .restoreNameTaken)
            #expect(model.archived.map(\.id) == [pets.id])
        }
    }

    /// Requirements 2.5 and 2.6: an expense refers to its category by identity, so whatever the
    /// list changes is what the expense resolves to, and archiving never detaches it.
    @Test func existingExpensesResolveToTheEditedAndArchivedCategory() async throws {
        try await withModel { model, fixture in
            let food = fixture.builtIn("food")
            let expense = try await fixture.repository.saveManual(
                ExpenseDraft(money: Money(amount: 5, currency: .eur), merchant: "Lidl", categoryID: food.id, paymentDate: Date()),
                at: Date()
            )
            try await fixture.repository.renameCategory(id: food.id, to: "Eating out")
            try await fixture.repository.restyleCategory(id: food.id, symbolName: "star", colorToken: "pink")
            await model.archive(food.id)
            let stored = try #require(try await fixture.repository.expense(id: expense.id))
            let resolved = try #require(model.archived.first { $0.id == stored.categoryID })
            #expect(resolved.name == "Eating out" && resolved.symbolName == "star" && resolved.colorToken == "pink")
        }
    }
    @Test func aStoreThatCannotBeReadShowsTheLoadFailure() async throws {
        let model = CategoryListModel(store: UnreadableCategoryStore())
        let observing = Task { await model.observe() }
        defer { observing.cancel() }
        #expect(await eventually { model.phase == .loadFailed })
    }
}

/// A store whose reads always fail.
private struct UnreadableCategoryStore: CategoryManaging {
    func categories() async throws -> [CategorySnapshot] { throw PersistenceError.storeUnavailable("test") }
    func addCategory(name: String, symbolName: String, colorToken: String, at date: Date) async throws -> CategorySnapshot {
        throw PersistenceError.storeUnavailable("test")
    }
    func renameCategory(id: UUID, to name: String, at date: Date) async throws {}
    func restyleCategory(id: UUID, symbolName: String, colorToken: String, at date: Date) async throws {}
    func archiveCategory(id: UUID, at date: Date) async throws {}
    func restoreCategory(id: UUID, at date: Date) async throws {}
    func changes() -> AsyncStream<Void> { AsyncStream { $0.finish() } }
}
