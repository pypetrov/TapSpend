import ExpenseCore
import Foundation
import Testing
@testable import TapSpend

/// Requirements 8.4 and 24.4: the card sheet's view model edits only the display name and color.
@MainActor
@Suite("Card form model")
struct CardFormModelTests {
    private func withForm(_ body: (CardFormModel, CategoryFixture, CardSnapshot) async throws -> Void) async throws {
        let fixture = try await CategoryFixture.make()
        defer { fixture.destroy() }
        let card = try await fixture.repository.seedCard(walletName: "UBB Visa")
        try await body(CardFormModel(store: fixture.repository, card: card), fixture, card)
    }

    @Test func aFormStartsFromTheStoredValuesWithNothingToSave() async throws {
        try await withForm { model, _, card in
            #expect(model.displayName == card.displayName && model.colorToken == card.colorToken)
            #expect(model.walletNames == ["UBB Visa"])
            #expect(model.message == nil)
            #expect(!model.canSave)
        }
    }

    @Test func theFormListsEveryWalletNameOfAMergedCard() async throws {
        let fixture = try await CategoryFixture.make()
        defer { fixture.destroy() }
        let target = try await fixture.repository.seedCard(walletName: "UBB Visa")
        let source = try await fixture.repository.seedCard(walletName: "Debit Mastercard")
        try await fixture.repository.mergeCard(source.id, into: target.id, at: Date())
        let merged = try #require(try await fixture.repository.cards().first)
        let model = CardFormModel(store: fixture.repository, card: merged)
        #expect(model.walletNames == ["UBB Visa", "Debit Mastercard"])
    }

    @Test func renamingAndRecoloringAreStoredAndTheWalletNameStillMatches() async throws {
        try await withForm { model, fixture, card in
            model.displayName = "  Everyday  card "
            model.colorToken = "pink"
            #expect(await model.save())
            let stored = try #require(try await fixture.repository.cards().first { $0.id == card.id })
            #expect(stored.displayName == "Everyday card" && stored.colorToken == "pink")
            #expect(stored.walletName == card.walletName)
            #expect(stored.normalizedWalletName == card.normalizedWalletName)
            let receipt = try await fixture.repository.capture(
                CapturedPaymentInput(amount: "1.00", cardName: "ubb visa"), at: Date(), defaultCurrency: .eur
            )
            #expect(receipt.expense.cardID == card.id)
        }
    }

    @Test func anEmptyDisplayNameIsRejectedWithAMessage() async throws {
        try await withForm { model, fixture, card in
            model.displayName = "   "
            #expect(model.message == "The display name can't be empty.")
            #expect(!model.canSave)
            #expect(!(await model.save()))
            let stored = try #require(try await fixture.repository.cards().first { $0.id == card.id })
            #expect(stored.displayName == card.displayName)
        }
    }

    @Test func changingOnlyTheColorKeepsTheDisplayName() async throws {
        try await withForm { model, fixture, card in
            model.colorToken = "purple"
            #expect(model.canSave)
            #expect(await model.save())
            let stored = try #require(try await fixture.repository.cards().first { $0.id == card.id })
            #expect(stored.displayName == card.displayName && stored.colorToken == "purple")
        }
    }

    @Test func extraSpacesAroundTheSameDisplayNameAreNotAChange() async throws {
        try await withForm { model, _, card in
            model.displayName = "  \(card.displayName)  "
            #expect(!model.canSave)
        }
    }

    @Test func aCardMergedAwayWhileTheFormIsOpenReportsThatItIsGone() async throws {
        try await withForm { model, fixture, card in
            let other = try await fixture.repository.seedCard(walletName: "Revolut")
            try await fixture.repository.mergeCard(card.id, into: other.id, at: Date())
            model.displayName = "Too late"
            #expect(!(await model.save()))
            #expect(model.message == CardIssue.notFound.message)
        }
    }
}
