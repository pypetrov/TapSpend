import Testing
@testable import ExpenseCore

@Suite("Category palette")
struct CategoryPaletteTests {
    @Test func everyBuiltInCategoryUsesAPaletteSymbolAndColor() {
        for category in CategoryCatalog.builtIn {
            #expect(CategoryPalette.isKnown(symbolName: category.symbolName), "\(category.name) symbol")
            #expect(CategoryPalette.isKnown(colorToken: category.colorToken), "\(category.name) color")
        }
    }

    @Test func offeredValuesAreDistinct() {
        #expect(Set(CategoryPalette.symbolNames).count == CategoryPalette.symbolNames.count)
        #expect(Set(CategoryPalette.colorTokens).count == CategoryPalette.colorTokens.count)
    }

    @Test func theDefaultsForANewCategoryAreOffered() {
        #expect(CategoryPalette.isKnown(symbolName: CategoryPalette.defaultSymbolName))
        #expect(CategoryPalette.isKnown(colorToken: CategoryPalette.defaultColorToken))
    }
}
