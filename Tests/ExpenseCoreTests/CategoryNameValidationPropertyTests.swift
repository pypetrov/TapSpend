import Foundation
import PropertyBased
import Testing
@testable import ExpenseCore

/// Feature: apple-pay-expense-tracker, Property 1: Category validation invariant.
/// Validates: Requirements 2.3, 2.4.
@Suite("Property 1: category validation invariant")
struct CategoryNameValidationPropertyTests {
    /// Reference rule written independently of the implementation.
    private static func expectedAcceptance(_ proposed: String, _ categories: [CategorySnapshot]) -> Bool {
        let trimmed = proposed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (1...30).contains(trimmed.count) else { return false }
        func key(_ text: String) -> String {
            text.split(whereSeparator: { $0.isWhitespace || $0.isNewline }).joined(separator: " ").lowercased()
        }
        return !categories.contains { $0.isActive && key($0.name) == key(trimmed) }
    }

    @Test func aNameIsAcceptedExactlyWhenItIsInRangeAndUnique() async {
        let catalog = zip(TestGen.shortName, Gen.bool).array(of: 0...8)
        await propertyCheck(
            count: 500,
            input: catalog, TestGen.name, Gen.int(in: 0...4), Gen.int(in: 0...8)
        ) { entries, fresh, mode, pick in
            let categories = entries.map { CategorySnapshot(name: $0.0, symbolName: "s", colorToken: "c", isArchived: $0.1) }

            // Half the time, propose a variant of an existing name so duplicates are common.
            var proposed = fresh
            if mode > 0, !categories.isEmpty {
                let base = categories[pick % categories.count].name
                switch mode {
                case 1: proposed = base.uppercased()
                case 2: proposed = "  " + base.lowercased() + " \n"
                case 3: proposed = base
                default: proposed = base + "x"
                }
            }

            let result = CategoryNameValidator.validate(proposed, among: categories)
            let accepted: Bool
            if case .success(let name) = result {
                accepted = true
                #expect(name == proposed.trimmingCharacters(in: .whitespacesAndNewlines))
            } else {
                accepted = false
            }
            #expect(accepted == Self.expectedAcceptance(proposed, categories), "proposed '\(proposed)'")

            // A rejected addition leaves the library exactly as it was; an accepted one adds exactly one.
            let library = CategoryLibrary(categories: categories)
            switch library.adding(name: proposed, symbolName: "s", colorToken: "c") {
            case .success(let updated):
                #expect(accepted)
                #expect(updated.categories.count == categories.count + 1)
                #expect(Array(updated.categories.dropLast()) == categories)
            case .failure:
                #expect(!accepted)
                #expect(library.categories == categories)
            }
        }
    }

    @Test func aCategoryAlwaysKeepsItsOwnNameWhenEdited() async {
        await propertyCheck(count: 200, input: TestGen.mediumName.filter { (1...30).contains($0.trimmingCharacters(in: .whitespacesAndNewlines).count) }) { name in
            let category = CategorySnapshot(name: name, symbolName: "s", colorToken: "c")
            let result = CategoryLibrary(categories: [category]).renaming(id: category.id, to: name.uppercased())
            if case .failure(let error) = result { Issue.record("renaming to its own name failed: \(error)") }
        }
    }
}
