import Foundation
import PropertyBased
import Testing
@testable import ExpenseCore

private let ids = (0..<10).map { _ in UUID() }
private let policy = QuickSetPolicy()

private func apply(_ commands: [QuickSetCommand], to start: [UUID]) -> Result<QuickSetState, QuickSetError> {
    var state = QuickSetState(defaultCategoryIDs: start)
    for command in commands {
        switch policy.apply(command, to: state, activeCategoryIDs: Set(ids)) {
        case .success(let next): state = next
        case .failure(let error): return .failure(error)
        }
    }
    return .success(state)
}

/// Requirements 1.3 and 3.1: choosing the default quick set while onboarding.
@Suite("Quick-set selection")
struct QuickSetSelectionTests {
    @Test func suggestedDefaultsAreFiveDistinctBuiltInCategories() {
        let selection = QuickSetSelection(CategoryCatalog.suggestedDefaultCategoryIDs)
        #expect(selection.ids.count == 5)
        #expect(selection.canSave)
        #expect(!selection.isFull)
    }

    @Test func togglingAddsAndRemoves() {
        var selection = QuickSetSelection([ids[0]])
        let added = selection.toggle(ids[1])
        #expect(added)
        #expect(selection.ids == [ids[0], ids[1]])
        let removed = selection.toggle(ids[0])
        #expect(removed)
        #expect(selection.ids == [ids[1]])
    }

    @Test func anEighthCategoryCannotBeAdded() {
        var selection = QuickSetSelection(Array(ids.prefix(7)))
        #expect(selection.isFull)
        let addedEighth = selection.toggle(ids[8])
        #expect(!addedEighth)
        #expect(selection.ids.count == 7)
        let removedWhenFull = selection.toggle(ids[0])
        #expect(removedWhenFull, "a chosen category can still be removed when full")
    }

    @Test func emptyAfterDeselectingEverythingCannotBeSaved() {
        var selection = QuickSetSelection([ids[0]])
        selection.toggle(ids[0])
        #expect(!selection.canSave)
        #expect(selection.commands(from: [ids[0]]).isEmpty)
    }

    @Test func initializerDropsRepeatsAndCapsAtSeven() {
        #expect(QuickSetSelection([ids[0], ids[0], ids[1]]).ids == [ids[0], ids[1]])
        #expect(QuickSetSelection(ids).ids == Array(ids.prefix(7)))
    }

    @Test func unchangedSelectionNeedsNoCommands() {
        #expect(QuickSetSelection([ids[0], ids[1]]).commands(from: [ids[0], ids[1]]).isEmpty)
    }

    @Test func reorderingAloneProducesOneReorder() {
        let commands = QuickSetSelection([ids[1], ids[0]]).commands(from: [ids[0], ids[1]])
        #expect(commands == [.reorder(.defaultSet, to: [ids[1], ids[0]])])
    }

    @Test func replacingTheWholeSetWorksWithoutPassingThroughAnInvalidState() throws {
        let selection = QuickSetSelection([ids[5], ids[6]])
        #expect(try apply(selection.commands(from: [ids[0], ids[1]]), to: [ids[0], ids[1]]).get().defaultCategoryIDs == selection.ids)
    }

    @Test func swappingOneCategoryInAFullSetRemovesBeforeAdding() throws {
        let full = Array(ids.prefix(7))
        let selection = QuickSetSelection(Array(full.dropFirst()) + [ids[8]])
        #expect(try apply(selection.commands(from: full), to: full).get().defaultCategoryIDs == selection.ids)
    }
}

/// Feature: apple-pay-expense-tracker, quick-set selection to commands.
/// **Validates: Requirements 1.3, 3.1, 3.2, 3.3**
@Suite("Quick-set selection properties")
struct QuickSetSelectionPropertyTests {
    static let someSet = Gen.int(in: 0...9).array(of: 1...7).map { TestGen.unique($0).map { ids[$0] } }

    @Test func theCommandsAlwaysTurnTheStoredSetIntoTheSelection() async {
        await propertyCheck(count: 500, input: Self.someSet, Self.someSet) { current, desired in
            let selection = QuickSetSelection(desired)
            let result = apply(selection.commands(from: current), to: current)
            #expect(result == .success(QuickSetState(defaultCategoryIDs: desired)))
        }
    }

    @Test func togglingNeverBreaksTheOneToSevenDistinctRule() async {
        await propertyCheck(count: 300, input: Gen.int(in: 0...9).array(of: 0...40)) { taps in
            var selection = QuickSetSelection([])
            for tap in taps {
                selection.toggle(ids[tap])
                #expect(selection.ids.count <= 7)
                #expect(Set(selection.ids).count == selection.ids.count)
            }
        }
    }
}
