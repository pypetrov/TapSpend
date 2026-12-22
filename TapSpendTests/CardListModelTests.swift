import ExpenseCore
import Foundation
import Testing
@testable import TapSpend

/// Requirements 8.4, 8.5 and 24.5: the card list follows the store, so renames, colors, merges and counts show at once.
@MainActor
@Suite("Card list model")
struct CardListModelTests {
    private func withModel(_ body: (CardListModel, CategoryFixture) async throws -> Void) async throws {
        let fixture = try await CategoryFixture.make()
        defer { fixture.destroy() }
        let model = CardListModel(store: fixture.repository)
        try await observing({ await model.observe() }, during: {
            #expect(await eventually { model.phase == .ready })
            try await body(model, fixture)
        })
    }

    @Test func aNewInstallHasNoCards() async throws {
        try await withModel { model, _ in
            #expect(model.cards.isEmpty)
        }
    }

    @Test func cardsAreSortedByDisplayNameIgnoringCaseAndComparingNumbersByValue() async throws {
        try await withModel { model, fixture in
            for name in ["Zeta", "alpha", "Card 10", "Card 2"] { try await fixture.repository.seedCard(walletName: name) }
            #expect(await eventually { model.cards.count == 4 })
            #expect(model.cards.map(\.displayName) == ["alpha", "Card 2", "Card 10", "Zeta"])
        }
    }

    @Test func aRenameAndARecolorShowInTheListWithoutReloading() async throws {
        try await withModel { model, fixture in
            let card = try await fixture.repository.seedCard(walletName: "UBB Visa")
            #expect(await eventually { model.cards.map(\.id) == [card.id] })
            try await fixture.repository.renameCard(id: card.id, displayName: "Everyday", at: Date())
            try await fixture.repository.recolorCard(id: card.id, colorToken: "red", at: Date())
            #expect(await eventually { model.cards.first?.displayName == "Everyday" && model.cards.first?.colorToken == "red" })
            #expect(model.cards.first?.walletName == "UBB Visa")
        }
    }

    @Test func aCardRegisteredByACaptureAppearsInTheList() async throws {
        try await withModel { model, fixture in
            _ = try await fixture.repository.capture(
                CapturedPaymentInput(amount: "3.00", cardName: "DSK Visa"), at: Date(), defaultCurrency: .eur
            )
            #expect(await eventually { model.cards.map(\.walletName) == ["DSK Visa"] })
        }
    }
    @Test func eachCardShowsItsPaymentCountFromOneGroupedQuery() async throws {
        try await withModel { model, fixture in
            for _ in 0..<2 {
                _ = try await fixture.repository.capture(
                    CapturedPaymentInput(amount: "3.00", cardName: "DSK Visa"), at: Date(), defaultCurrency: .eur)
            }
            _ = try await fixture.repository.capture(
                CapturedPaymentInput(amount: "4.00", cardName: "UBB"), at: Date(), defaultCurrency: .eur)
            let empty = try await fixture.repository.seedCard(walletName: "Unused")
            #expect(await eventually { model.cards.count == 3 && model.paymentCounts.values.reduce(0, +) == 3 })
            let counts = model.cards.map { "\($0.walletName)=\(model.paymentCount(of: $0))" }
            #expect(counts == ["DSK Visa=2", "UBB=1", "Unused=0"])
            #expect(model.paymentCounts[empty.id] == nil)
        }
    }

    @Test func aMergeMovesTheCountAndRemovesTheSourceFromTheList() async throws {
        try await withModel { model, fixture in
            _ = try await fixture.repository.capture(
                CapturedPaymentInput(amount: "3.00", cardName: "DSK Visa"), at: Date(), defaultCurrency: .eur)
            _ = try await fixture.repository.capture(
                CapturedPaymentInput(amount: "4.00", cardName: "UBB"), at: Date(), defaultCurrency: .eur)
            #expect(await eventually { model.cards.count == 2 })
            let dsk = try #require(model.cards.first { $0.walletName == "DSK Visa" })
            let ubb = try #require(model.cards.first { $0.walletName == "UBB" })
            try await fixture.repository.mergeCard(dsk.id, into: ubb.id, at: Date())
            #expect(await eventually { model.cards.map(\.id) == [ubb.id] })
            #expect(await eventually { model.paymentCounts == [ubb.id: 2] })
            #expect(model.cards.first?.aliases.count == 2)
        }
    }
}
