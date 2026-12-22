import ExpenseCore
import Foundation
import Testing
@testable import TapSpend

/// Requirements 24.5 and 24.7 to 24.12 through the merge screen's view model, on a real store.
@MainActor
@Suite("Card merge model")
struct CardMergeModelTests {
    /// "Debit Mastercard" with three payments and "UBB" with one.
    private func withCards(
        _ body: (CardMergeModel, CategoryFixture, _ source: CardSnapshot, _ target: CardSnapshot) async throws -> Void
    ) async throws {
        let fixture = try await CategoryFixture.make()
        defer { fixture.destroy() }
        for _ in 0..<3 {
            _ = try await fixture.repository.capture(
                CapturedPaymentInput(amount: "2.00", cardName: "Debit Mastercard"), at: Date(), defaultCurrency: .eur)
        }
        _ = try await fixture.repository.capture(
            CapturedPaymentInput(amount: "9.00", cardName: "UBB"), at: Date(), defaultCurrency: .eur)
        let cards = try await fixture.repository.cards()
        let source = try #require(cards.first { $0.walletName == "Debit Mastercard" })
        let target = try #require(cards.first { $0.walletName == "UBB" })
        try await fixture.repository.renameCard(id: target.id, displayName: "UBB card", at: Date())
        let model = CardMergeModel(store: fixture.repository, sourceID: source.id)
        await model.load()
        let renamedTarget = try #require(try await fixture.repository.cards().first { $0.id == target.id })
        try await body(model, fixture, source, renamedTarget)
    }

    @Test func theTargetsAreTheOtherCardsAndTheSourceCountsItsPayments() async throws {
        try await withCards { model, _, source, target in
            #expect(model.phase == .ready)
            #expect(model.targets.map(\.id) == [target.id])
            #expect(model.source?.id == source.id)
            #expect(model.paymentCount == 3)
        }
    }

    @Test func theConfirmationStatesThePaymentsAndTheWalletNameThatMove() async throws {
        try await withCards { model, _, _, target in
            #expect(model.confirmationMessage(for: target) == "Move 3 payments and the Wallet name “Debit Mastercard” to UBB card?")
        }
    }

    @Test func mergingMovesPaymentsAndWalletNamesAndRemovesTheSource() async throws {
        try await withCards { model, fixture, _, target in
            #expect(await model.merge(into: target))
            let cards = try await fixture.repository.cards()
            #expect(cards.map(\.id) == [target.id])
            #expect(cards.first?.displayName == "UBB card")
            #expect(cards.first?.aliases.map(\.walletName) == ["UBB", "Debit Mastercard"])
            let counts = try await fixture.repository.cardPaymentCounts()
            #expect(counts == [target.id: 4])
            let later = try await fixture.repository.capture(
                CapturedPaymentInput(amount: "1.00", cardName: "debit mastercard"), at: Date(), defaultCurrency: .eur)
            #expect(later.expense.cardID == target.id)
            #expect(!later.registeredNewCard)
        }
    }

    @Test func aSourceAlreadyMergedAwayReportsThatTheCardIsGone() async throws {
        try await withCards { model, fixture, source, target in
            try await fixture.repository.mergeCard(source.id, into: target.id, at: Date())
            #expect(!(await model.merge(into: target)))
            #expect(model.issue == .notFound)
        }
    }

    @Test func aCardThatIsTheOnlyOneHasNoTargets() async throws {
        let fixture = try await CategoryFixture.make()
        defer { fixture.destroy() }
        let only = try await fixture.repository.seedCard(walletName: "Revolut")
        let model = CardMergeModel(store: fixture.repository, sourceID: only.id)
        await model.load()
        #expect(model.phase == .ready && model.targets.isEmpty && model.paymentCount == 0)
    }

    @Test func aSourceThatDoesNotExistIsReported() async throws {
        let fixture = try await CategoryFixture.make()
        defer { fixture.destroy() }
        let model = CardMergeModel(store: fixture.repository, sourceID: UUID())
        await model.load()
        #expect(model.source == nil && model.issue == .notFound)
    }
}
