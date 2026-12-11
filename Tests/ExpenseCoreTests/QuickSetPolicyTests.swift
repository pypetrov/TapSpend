import Foundation
import Testing
@testable import ExpenseCore

private let ids = (0..<10).map { _ in UUID() }
private let active = Set(ids)
private let policy = QuickSetPolicy()
private let cardA = UUID()
private let cardB = UUID()

private func state(_ defaults: [Int], cards: [UUID: [Int]] = [:]) -> QuickSetState {
    QuickSetState(defaultCategoryIDs: defaults.map { ids[$0] }, cardCategoryIDs: cards.mapValues { $0.map { ids[$0] } })
}

@Suite("Quick set policy")
struct QuickSetPolicyTests {
    @Test func addAppendsToTheEnd() throws {
        let result = try policy.apply(.add(categoryID: ids[3], to: .defaultSet), to: state([0, 1]), activeCategoryIDs: active).get()
        #expect(result == state([0, 1, 3]))
    }

    @Test func aSetHoldsAtMostSevenCategories() throws {
        let full = state([0, 1, 2, 3, 4, 5, 6])
        #expect(policy.apply(.add(categoryID: ids[7], to: .defaultSet), to: full, activeCategoryIDs: active) == .failure(.atMostSeven))
        let six = state([0, 1, 2, 3, 4, 5])
        #expect(try policy.apply(.add(categoryID: ids[6], to: .defaultSet), to: six, activeCategoryIDs: active).get().defaultCategoryIDs.count == 7)
    }

    @Test func duplicatesAndInactiveCategoriesAreRejected() {
        #expect(policy.apply(.add(categoryID: ids[0], to: .defaultSet), to: state([0]), activeCategoryIDs: active) == .failure(.alreadyInSet))
        #expect(policy.apply(.add(categoryID: UUID(), to: .defaultSet), to: state([0]), activeCategoryIDs: active) == .failure(.categoryNotActive))
        #expect(policy.apply(.add(categoryID: ids[1], to: .defaultSet), to: state([0]), activeCategoryIDs: active.subtracting([ids[1]])) == .failure(.categoryNotActive))
    }

    @Test func theLastCategoryCannotBeRemoved() {
        #expect(policy.apply(.remove(categoryID: ids[0], from: .defaultSet), to: state([0]), activeCategoryIDs: active) == .failure(.atLeastOneRequired))
        #expect(policy.apply(.remove(categoryID: ids[0], from: .card(cardA)), to: state([1], cards: [cardA: [0]]), activeCategoryIDs: active) == .failure(.atLeastOneRequired))
    }

    @Test func removingFromAMultiCategorySetWorks() throws {
        let result = try policy.apply(.remove(categoryID: ids[1], from: .defaultSet), to: state([0, 1, 2]), activeCategoryIDs: active).get()
        #expect(result == state([0, 2]))
        #expect(policy.apply(.remove(categoryID: ids[5], from: .defaultSet), to: state([0, 1]), activeCategoryIDs: active) == .failure(.notInSet))
    }

    @Test func reorderingKeepsMembership() throws {
        let result = try policy.apply(.reorder(.defaultSet, to: [ids[2], ids[0], ids[1]]), to: state([0, 1, 2]), activeCategoryIDs: active).get()
        #expect(result.defaultCategoryIDs == [ids[2], ids[0], ids[1]])
        #expect(policy.apply(.reorder(.defaultSet, to: [ids[0], ids[1]]), to: state([0, 1, 2]), activeCategoryIDs: active) == .failure(.invalidReorder))
        #expect(policy.apply(.reorder(.defaultSet, to: [ids[0], ids[1], ids[5]]), to: state([0, 1, 2]), activeCategoryIDs: active) == .failure(.invalidReorder))
        #expect(policy.apply(.reorder(.defaultSet, to: [ids[0], ids[0], ids[1]]), to: state([0, 1, 2]), activeCategoryIDs: active) == .failure(.invalidReorder))
    }

    @Test func addingToACardCreatesAnOverride() throws {
        let result = try policy.apply(.add(categoryID: ids[4], to: .card(cardA)), to: state([0, 1]), activeCategoryIDs: active).get()
        #expect(result.cardCategoryIDs[cardA] == [ids[4]])
        #expect(result.defaultCategoryIDs == [ids[0], ids[1]])
    }

    @Test func archivingRemovesTheCategoryEverywhere() throws {
        let start = state([0, 1, 2], cards: [cardA: [1, 3], cardB: [4]])
        let result = try policy.apply(.archive(categoryID: ids[1]), to: start, activeCategoryIDs: active).get()
        #expect(result.defaultCategoryIDs == [ids[0], ids[2]])
        #expect(result.cardCategoryIDs[cardA] == [ids[3]])
        #expect(result.cardCategoryIDs[cardB] == [ids[4]])
    }

    @Test func archivingTheOnlyCategoryOfACardDeletesItsOverride() throws {
        let start = state([0, 1], cards: [cardA: [5]])
        let result = try policy.apply(.archive(categoryID: ids[5]), to: start, activeCategoryIDs: active).get()
        #expect(result.cardCategoryIDs[cardA] == nil)
        #expect(policy.categories(for: cardA, in: result) == [ids[0], ids[1]])
    }

    @Test func archivingTheOnlyDefaultCategoryIsRejected() {
        #expect(policy.apply(.archive(categoryID: ids[0]), to: state([0], cards: [cardA: [1]]), activeCategoryIDs: active) == .failure(.cannotArchiveOnlyDefaultCategory))
    }

    @Test func resetDeletesTheOverride() throws {
        let result = try policy.apply(.reset(cardID: cardA), to: state([0], cards: [cardA: [1, 2]]), activeCategoryIDs: active).get()
        #expect(result.cardCategoryIDs.isEmpty)
    }

    @Test func resolutionPrefersTheCardOverride() {
        let s = state([0, 1], cards: [cardA: [3, 2]])
        #expect(policy.categories(for: cardA, in: s) == [ids[3], ids[2]])
        #expect(policy.categories(for: cardB, in: s) == [ids[0], ids[1]])
        #expect(policy.categories(for: nil, in: s) == [ids[0], ids[1]])
    }

    @Test func validityRequiresOneToSevenDistinctActiveCategories() {
        #expect(policy.isValid(state([0]), activeCategoryIDs: active))
        #expect(!policy.isValid(state([]), activeCategoryIDs: active))
        #expect(!policy.isValid(state([0, 0]), activeCategoryIDs: active))
        #expect(!policy.isValid(state([0, 1, 2, 3, 4, 5, 6, 7]), activeCategoryIDs: active))
        #expect(!policy.isValid(state([0], cards: [cardA: []]), activeCategoryIDs: active))
        #expect(!policy.isValid(state([0]), activeCategoryIDs: []))
    }
}
