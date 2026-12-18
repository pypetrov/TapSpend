import ExpenseCore
import Foundation
import Testing
@testable import TapSpend

/// Requirements 8.4, 8.6 and 8.7 through the add and edit card form's view model.
@MainActor
@Suite("Card form model")
struct CardFormModelTests {
    private func withForm(
        _ mode: (CardSnapshot?) -> CardFormModel.Mode,
        existing: String? = "UBB Visa",
        _ body: (CardFormModel, CategoryFixture, CardSnapshot?) async throws -> Void
    ) async throws {
        let fixture = try await CategoryFixture.make()
        defer { fixture.destroy() }
        let card = try await existing.asyncMap { try await fixture.repository.addCard(walletName: $0) }
        let model = CardFormModel(store: fixture.repository, mode: mode(card))
        await model.load()
        try await body(model, fixture, card)
    }

    private func withAddForm(_ body: (CardFormModel, CategoryFixture, CardSnapshot?) async throws -> Void) async throws {
        try await withForm({ _ in .add }, body)
    }

    private func withEditForm(_ body: (CardFormModel, CategoryFixture, CardSnapshot) async throws -> Void) async throws {
        try await withForm({ .edit($0!) }) { model, fixture, card in try await body(model, fixture, card!) }
    }

    // MARK: Add (requirements 8.6 and 8.7)

    @Test func aNewFormStartsQuietAndNotSavable() async throws {
        try await withAddForm { model, _, _ in
            #expect(model.message == nil)
            #expect(!model.canSave)
            #expect(model.isWalletNameEditable)
            #expect(model.colorToken == CategoryPalette.defaultColorToken)
        }
    }

    @Test func aWhitespaceOnlyWalletNameIsRejectedWithAMessage() async throws {
        try await withAddForm { model, _, _ in
            model.walletName = "   "
            #expect(model.message == CardIssue.walletNameEmpty.message)
            #expect(model.message == "Enter the Wallet name of the card.")
            #expect(!model.canSave)
        }
    }

    @Test func aWalletNameThatMatchesAnotherCardIsRejectedWithAMessage() async throws {
        try await withAddForm { model, fixture, _ in
            let before = try await fixture.repository.cards().count
            model.walletName = "UBB Visa"
            #expect(model.message == "Another card already uses this Wallet name.")
            #expect(!model.canSave)
            #expect(!(await model.save()))
            let after = try await fixture.repository.cards().count
            #expect(after == before)
        }
    }

    @Test func aWalletNameThatMatchesAfterNormalizingIsRejected() async throws {
        try await withAddForm { model, _, _ in
            for variant in ["ubb visa", "  UBB    VISA ", "Ubb Vísa"] {
                model.walletName = variant
                #expect(model.message == CardIssue.walletNameDuplicate.message, "\(variant)")
                #expect(!model.canSave)
            }
        }
    }

    @Test func savingRegistersTheCardWithTheTrimmedWalletNameAndChosenColor() async throws {
        try await withAddForm { model, fixture, _ in
            model.walletName = "  DSK   Mastercard "
            model.colorToken = "teal"
            #expect(model.message == nil)
            #expect(await model.save())
            let created = try #require(try await fixture.repository.cards().first { $0.walletName == "DSK Mastercard" })
            #expect(created.displayName == "DSK Mastercard")
            #expect(created.colorToken == "teal")
        }
    }

    @Test func aDisplayNameGivenWhenAddingIsKeptApartFromTheWalletName() async throws {
        try await withAddForm { model, fixture, _ in
            model.walletName = "Revolut"
            model.displayName = " My  Revolut "
            #expect(await model.save())
            let created = try #require(try await fixture.repository.cards().first { $0.walletName == "Revolut" })
            #expect(created.displayName == "My Revolut")
        }
    }

    /// Requirement 8.6: a later capture with a matching Wallet name links to the manual card.
    @Test func aLaterCaptureWithAMatchingWalletNameLinksToTheManualCard() async throws {
        try await withAddForm { model, fixture, _ in
            model.walletName = "Revolut Metal"
            #expect(await model.save())
            let created = try #require(try await fixture.repository.cards().first { $0.walletName == "Revolut Metal" })
            let receipt = try await fixture.repository.capture(
                CapturedPaymentInput(amount: "5.00", merchant: "Cafe", cardName: "revolut  METAL"),
                at: Date(), defaultCurrency: .eur
            )
            #expect(receipt.expense.cardID == created.id)
            #expect(!receipt.registeredNewCard)
        }
    }

    @Test func aWalletNameTakenAfterTheFormOpenedIsReportedWhenSaving() async throws {
        try await withAddForm { model, fixture, _ in
            model.walletName = "DSK Debit"
            try await fixture.repository.addCard(walletName: "dsk debit")
            #expect(!(await model.save()))
            #expect(model.message == CardIssue.walletNameDuplicate.message)
        }
    }

    // MARK: Edit (requirement 8.4)

    @Test func anEditStartsFromTheStoredValuesWithNothingToSave() async throws {
        try await withEditForm { model, _, card in
            #expect(model.walletName == card.walletName && model.displayName == card.displayName)
            #expect(model.colorToken == card.colorToken)
            #expect(!model.isWalletNameEditable)
            #expect(model.message == nil)
            #expect(!model.canSave)
        }
    }

    @Test func theWalletNameCannotBeChangedAfterTheCardExists() async throws {
        try await withEditForm { model, fixture, card in
            model.walletName = "Something else"
            #expect(model.walletName == card.walletName)
            model.displayName = "Everyday"
            #expect(await model.save())
            let stored = try #require(try await fixture.repository.cards().first { $0.id == card.id })
            #expect(stored.walletName == card.walletName)
            #expect(stored.normalizedWalletName == card.normalizedWalletName)
        }
    }

    @Test func renamingAndRecoloringAreStoredAndTheOldWalletNameStillMatches() async throws {
        try await withEditForm { model, fixture, card in
            model.displayName = "  Everyday  card "
            model.colorToken = "pink"
            #expect(await model.save())
            let stored = try #require(try await fixture.repository.cards().first { $0.id == card.id })
            #expect(stored.displayName == "Everyday card" && stored.colorToken == "pink")
            let receipt = try await fixture.repository.capture(
                CapturedPaymentInput(amount: "1.00", cardName: "ubb visa"), at: Date(), defaultCurrency: .eur
            )
            #expect(receipt.expense.cardID == card.id)
        }
    }

    @Test func anEmptyDisplayNameIsRejectedWithAMessage() async throws {
        try await withEditForm { model, _, _ in
            model.displayName = "   "
            #expect(model.message == "The display name can't be empty.")
            #expect(!model.canSave)
        }
    }

    @Test func changingOnlyTheColorKeepsTheDisplayName() async throws {
        try await withEditForm { model, fixture, card in
            model.colorToken = "purple"
            #expect(model.canSave)
            #expect(await model.save())
            let stored = try #require(try await fixture.repository.cards().first { $0.id == card.id })
            #expect(stored.displayName == card.displayName && stored.colorToken == "purple")
        }
    }

    @Test func extraSpacesAroundTheSameDisplayNameAreNotAChange() async throws {
        try await withEditForm { model, _, card in
            model.displayName = "  \(card.displayName)  "
            #expect(!model.canSave)
        }
    }
}

private extension Optional {
    func asyncMap<T>(_ transform: (Wrapped) async throws -> T) async rethrows -> T? {
        switch self {
        case .none: return nil
        case .some(let value): return try await transform(value)
        }
    }
}
