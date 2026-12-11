import Foundation
import Testing
@testable import ExpenseCore

@Suite("Category catalog")
struct CategoryCatalogTests {
    @Test func containsTheTwentyTwoRequiredCategories() {
        let names = CategoryCatalog.builtIn.map(\.name)
        #expect(names == ["Groceries", "Food", "Coffee", "Drinks", "Cigarettes", "Transport", "Fuel", "Shopping",
                          "Tech", "Sport", "Health", "Beauty", "Home", "Bills", "Subscriptions", "Entertainment",
                          "Travel", "Gifts", "Pets", "Kids", "Education", "Other"])
    }

    @Test func identifiersKeysAndNamesAreUniqueAndComplete() {
        let all = CategoryCatalog.builtIn
        #expect(Set(all.map(\.id)).count == all.count)
        #expect(Set(all.compactMap(\.builtInKey)).count == all.count)
        #expect(Set(all.map { $0.name.lowercased() }).count == all.count)
        for category in all {
            #expect(category.isActive)
            #expect(!category.symbolName.isEmpty)
            #expect(!category.colorToken.isEmpty)
        }
    }

    @Test func identifiersNeverChange() {
        // These values are persisted; a change here would orphan stored expenses.
        #expect(CategoryCatalog.category(forKey: "groceries")?.id.uuidString == "9A97E278-F316-54AE-924D-AB42C03C9CD9")
        #expect(CategoryCatalog.category(forKey: "drinks")?.id.uuidString == "A94734E0-49FA-55B7-9695-3207497EDD08")
    }

    @Test func suggestedDefaultsAreTheFiveFromOnboarding() {
        let names = CategoryCatalog.suggestedDefaultCategoryIDs.compactMap { id in CategoryCatalog.builtIn.first { $0.id == id }?.name }
        #expect(names == ["Groceries", "Food", "Drinks", "Cigarettes", "Transport"])
    }
}

@Suite("Category names and library")
struct CategoryLibraryTests {
    private let seeded = CategoryLibrary.seeded

    @Test func validNamesAreTrimmedAndAccepted() {
        #expect(CategoryNameValidator.validate("  Cinema  ", among: seeded.categories) == .success("Cinema"))
    }

    @Test func emptyAndTooLongNamesAreRejected() {
        #expect(CategoryNameValidator.validate("", among: []) == .failure(.empty))
        #expect(CategoryNameValidator.validate(" \n\t ", among: []) == .failure(.empty))
        #expect(CategoryNameValidator.validate(String(repeating: "a", count: 30), among: []) == .success(String(repeating: "a", count: 30)))
        #expect(CategoryNameValidator.validate(String(repeating: "a", count: 31), among: []) == .failure(.tooLong(maximum: 30)))
    }

    @Test func lengthCountsCharactersNotBytes() {
        #expect(CategoryNameValidator.validate(String(repeating: "я", count: 30), among: []) != .failure(.tooLong(maximum: 30)))
        #expect(CategoryNameValidator.validate(String(repeating: "👨‍👩‍👧", count: 30), among: []) != .failure(.tooLong(maximum: 30)))
        #expect(CategoryNameValidator.validate(String(repeating: "👨‍👩‍👧", count: 31), among: []) == .failure(.tooLong(maximum: 30)))
    }

    @Test func duplicatesIgnoreCaseAndSurroundingSpace() {
        #expect(CategoryNameValidator.validate("groceries", among: seeded.categories) == .failure(.duplicate))
        #expect(CategoryNameValidator.validate("  GROCERIES ", among: seeded.categories) == .failure(.duplicate))
    }

    @Test func archivedCategoriesDoNotBlockTheirName() throws {
        let groceries = try #require(CategoryCatalog.category(forKey: "groceries"))
        let archived = try seeded.archiving(id: groceries.id).get()
        #expect(CategoryNameValidator.validate("Groceries", among: archived.categories) == .success("Groceries"))
    }

    @Test func aCategoryMayKeepItsOwnNameWhenEdited() throws {
        let groceries = try #require(CategoryCatalog.category(forKey: "groceries"))
        #expect(seeded.renaming(id: groceries.id, to: "GROCERIES").isSuccess)
    }

    @Test func addingAndRenamingKeepIdentity() throws {
        let id = UUID()
        let added = try seeded.adding(name: "Cinema", symbolName: "film", colorToken: "red", id: id).get()
        #expect(added.categories.count == 23)
        #expect(added.category(id: id)?.isActive == true)
        let renamed = try added.renaming(id: id, to: "Movies").get()
        #expect(renamed.category(id: id)?.name == "Movies")
        #expect(renamed.categories.count == 23)
    }

    @Test func rejectedChangesLeaveTheLibraryUnchanged() {
        #expect(seeded.adding(name: "Food", symbolName: "x", colorToken: "x") == .failure(.invalidName(.duplicate)))
        #expect(seeded.renaming(id: UUID(), to: "Anything") == .failure(.unknownCategory))
        #expect(seeded == CategoryLibrary.seeded)
    }

    @Test func restoringIsRefusedWhileAnActiveCategoryHasTheName() throws {
        let food = try #require(CategoryCatalog.category(forKey: "food"))
        var library = try seeded.archiving(id: food.id).get()
        library = try library.adding(name: "food", symbolName: "fork.knife", colorToken: "orange").get()
        #expect(library.restoring(id: food.id) == .failure(.invalidName(.duplicate)))
    }

    @Test func archiveAndRestoreRoundTrip() throws {
        let tech = try #require(CategoryCatalog.category(forKey: "tech"))
        let archived = try seeded.archiving(id: tech.id).get()
        #expect(archived.category(id: tech.id)?.isArchived == true)
        #expect(!archived.activeCategoryIDs.contains(tech.id))
        #expect(try archived.restoring(id: tech.id).get() == seeded)
    }
}

@Suite("Text normalisation")
struct TextNormalizerTests {
    @Test func walletNamesIgnoreCaseWhitespaceAndDiacritics() {
        let expected = TextNormalizer.walletOrMerchant("UBB Visa")
        #expect(expected == "ubb visa")
        #expect(TextNormalizer.walletOrMerchant("  ubb   VISA ") == expected)
        #expect(TextNormalizer.walletOrMerchant("UBB\u{00A0}Visa") == expected)
        #expect(TextNormalizer.walletOrMerchant("Café Nero") == TextNormalizer.walletOrMerchant("CAFE NERO"))
        #expect(TextNormalizer.walletOrMerchant("Cafe\u{0301} Nero") == TextNormalizer.walletOrMerchant("Café Nero"))
    }

    @Test func cyrillicNamesFoldCase() {
        #expect(TextNormalizer.walletOrMerchant("ДСК Дебитна") == TextNormalizer.walletOrMerchant("дск ДЕБИТНА"))
    }

    @Test func categoryNamesIgnoreCaseButNotDiacritics() {
        #expect(TextNormalizer.categoryName(" Café ") == TextNormalizer.categoryName("CAFÉ"))
        #expect(TextNormalizer.categoryName("Café") != TextNormalizer.categoryName("Cafe"))
    }

    @Test func normalisingTwiceChangesNothing() {
        for sample in ["  Mixed   CASE é ", "Revolut\tVisa", "", "   "] {
            let once = TextNormalizer.walletOrMerchant(sample)
            #expect(TextNormalizer.walletOrMerchant(once) == once)
        }
    }
}

@Suite("Card registry")
struct CardRegistryTests {
    @Test func unknownWalletNamesRegisterANewCard() throws {
        let result = try #require(CardRegistry().resolving(walletName: "  UBB   Visa Debit "))
        #expect(result.registry.cards.count == 1)
        #expect(result.card.walletName == "UBB Visa Debit")
        #expect(result.card.displayName == "UBB Visa Debit")
    }

    @Test func matchingNamesLinkToTheExistingCard() throws {
        let first = try #require(CardRegistry().resolving(walletName: "UBB Visa"))
        let second = try #require(first.registry.resolving(walletName: "ubb  VISA"))
        #expect(second.card.id == first.card.id)
        #expect(second.registry.cards.count == 1)
    }

    @Test func emptyNamesProduceNoCard() {
        #expect(CardRegistry().resolving(walletName: "") == nil)
        #expect(CardRegistry().resolving(walletName: "  \n ") == nil)
    }

    @Test func renamingChangesOnlyTheDisplayNameAndKeepsMatching() throws {
        let created = try #require(CardRegistry().resolving(walletName: "Revolut Mastercard"))
        let renamed = try created.registry.renaming(id: created.card.id, displayName: "Revolut").get()
        #expect(renamed.card(id: created.card.id)?.displayName == "Revolut")
        #expect(renamed.card(id: created.card.id)?.walletName == "Revolut Mastercard")
        #expect(renamed.match(walletName: "REVOLUT mastercard")?.id == created.card.id)
        #expect(renamed.match(walletName: "Revolut") == nil)
    }

    @Test func manualCardsMatchLaterCaptures() throws {
        let registry = try CardRegistry().adding(walletName: "DSK Visa", displayName: "DSK").get()
        let captured = try #require(registry.resolving(walletName: "dsk visa"))
        #expect(captured.card.displayName == "DSK")
        #expect(captured.registry.cards.count == 1)
    }

    @Test func duplicateWalletNamesAreRejected() throws {
        let registry = try CardRegistry().adding(walletName: "DSK Visa").get()
        let existing = try #require(registry.cards.first)
        #expect(registry.adding(walletName: " DSK  VISA ") == .failure(.duplicateWalletName(existing: existing.id)))
        let other = try registry.adding(walletName: "UBB").get()
        let ubb = try #require(other.match(walletName: "UBB"))
        #expect(other.changingWalletName(id: ubb.id, to: "dsk visa") == .failure(.duplicateWalletName(existing: existing.id)))
        #expect(other.changingWalletName(id: ubb.id, to: "UBB Mastercard").isSuccess)
        #expect(registry.adding(walletName: "  ") == .failure(.emptyWalletName))
    }
}

private extension Result {
    var isSuccess: Bool { if case .success = self { return true } else { return false } }
}
