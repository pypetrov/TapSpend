import ExpenseCore
import Foundation
import Testing
@testable import TapSpend

/// Requirements 8.4 and 8.5: the card list follows the store, so renames and colors show at once.
@MainActor
@Suite("Card list model")
struct CardListModelTests {
    private func withModel(_ body: (CardListModel, CategoryFixture) async throws -> Void) async throws {
        let fixture = try await CategoryFixture.make()
        defer { fixture.destroy() }
        let model = CardListModel(store: fixture.repository)
        let observing = Task { await model.observe() }
        defer { observing.cancel() }
        #expect(await eventually { model.phase == .ready })
        try await body(model, fixture)
    }

    @Test func aNewInstallHasNoCards() async throws {
        try await withModel { model, _ in
            #expect(model.cards.isEmpty)
        }
    }

    @Test func cardsAreSortedByDisplayNameIgnoringCaseAndComparingNumbersByValue() async throws {
        try await withModel { model, fixture in
            for name in ["Zeta", "alpha", "Card 10", "Card 2"] { try await fixture.repository.addCard(walletName: name) }
            #expect(await eventually { model.cards.count == 4 })
            #expect(model.cards.map(\.displayName) == ["alpha", "Card 2", "Card 10", "Zeta"])
        }
    }

    @Test func aRenameAndARecolorShowInTheListWithoutReloading() async throws {
        try await withModel { model, fixture in
            let card = try await fixture.repository.addCard(walletName: "UBB Visa")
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
}
