import ExpenseCore
import Foundation
import Testing
@testable import TapSpend

/// One set of Wallet field values as a Shortcuts Transaction automation could pass them, with
/// what the app must store for it.
struct WalletFixture: Sendable, CustomTestStringConvertible {
    let name: String
    let amount: String?
    let merchant: String?
    let cardName: String?
    /// The amount the parser must read, or nil when the text is missing or unreadable.
    let expectedMoney: Money?

    var testDescription: String { name }

    /// Unreadable amount text is kept as typed so the user can fix it (requirement 6.4).
    var expectedRawAmountText: String? { expectedMoney == nil ? amount : nil }

    private static func money(_ amount: String, _ currency: CurrencyCode) -> Money {
        Money(amount: Decimal(string: amount, locale: Locale(identifier: "en_US_POSIX"))!, currency: currency)
    }

    static let all: [WalletFixture] = [
        .init(name: "euro prefix", amount: "€12.50", merchant: "Lidl", cardName: "UBB Visa",
              expectedMoney: money("12.50", .eur)),
        .init(name: "leva suffix with Cyrillic merchant", amount: "12,50 лв.", merchant: "Кауфланд България",
              cardName: "DSK Mastercard", expectedMoney: money("12.50", .bgn)),
        .init(name: "ISO code prefix", amount: "BGN 7.30", merchant: "Фантастико", cardName: "Revolut",
              expectedMoney: money("7.30", .bgn)),
        .init(name: "dollar with accented merchant", amount: "$4.00", merchant: "Café Zürich", cardName: "Revolut",
              expectedMoney: money("4.00", .usd)),
        .init(name: "grouped thousands with no-break spaces", amount: "1\u{00A0}234,56\u{00A0}лв.",
              merchant: "Мебели Ико", cardName: "DSK Mastercard", expectedMoney: money("1234.56", .bgn)),
        .init(name: "amount wrapped in direction marks", amount: "\u{200F}12,50 лв.\u{200E}", merchant: "Billa",
              cardName: "UBB Visa", expectedMoney: money("12.50", .bgn)),
        .init(name: "unreadable amount", amount: "по договаряне", merchant: "Лидл", cardName: "UBB Visa",
              expectedMoney: nil),
        .init(name: "missing amount", amount: nil, merchant: "Билла", cardName: "UBB Visa", expectedMoney: nil),
        .init(name: "missing merchant and card", amount: "€3.00", merchant: nil, cardName: nil,
              expectedMoney: money("3.00", .eur)),
        .init(name: "every field missing", amount: nil, merchant: nil, cardName: nil, expectedMoney: nil),
    ]
}

/// How the user is brought to the category picker after the payment is stored.
enum DeliveryPath: CaseIterable, Sendable, CustomTestStringConvertible {
    /// The app is on screen; the picker opens directly (requirement 9.1).
    case alreadyForeground
    /// The app is in the background and the system lets it come forward (requirement 9.1).
    case continuedInForeground
    /// The app cannot come forward; a notification stands in for the picker (requirement 9.2).
    case fallbackNotification

    var foreground: ForegroundState {
        switch self {
        case .alreadyForeground: .active
        case .continuedInForeground: .canContinue
        case .fallbackNotification: .unavailable
        }
    }

    var expectedContinuationRequests: Int { self == .continuedInForeground ? 1 : 0 }
    var expectsNotification: Bool { self == .fallbackNotification }

    var testDescription: String {
        switch self {
        case .alreadyForeground: "already in the foreground"
        case .continuedInForeground: "continued in the foreground"
        case .fallbackNotification: "fallback notification"
        }
    }
}

private extension CaptureRig {
    func log(_ fixture: WalletFixture) async throws -> LoggedPayment {
        try await log(amount: fixture.amount, merchant: fixture.merchant, cardName: fixture.cardName)
    }
}

/// The CI capture smoke test (task 6.6): representative Wallet fields go through the real intent,
/// coordinator, router and notification client into a SQLite store. The store is then closed and
/// reopened from the same file, because a captured payment must outlive the process that saved it.
/// CI runs this suite on its own (`-only-testing:TapSpendTests/CaptureSmokeTests`) as well as in
/// the full unit suite; rename it only together with `scripts/ci/run-capture-smoke.sh`.
@MainActor
@Suite("Capture smoke")
struct CaptureSmokeTests {
    @Test(arguments: WalletFixture.all, DeliveryPath.allCases)
    func aCapturedPaymentIsRoutedToTheUserAndSurvivesReopeningTheStore(fixture: WalletFixture, path: DeliveryPath) async throws {
        let rig = try await CaptureRig.make(foreground: path.foreground)
        defer { rig.destroy() }
        let payment = try await rig.log(fixture)
        let expense = payment.expense

        // Routing: the picker is queued for this payment on every path; the notification exists
        // only when the app could not come forward, and it leads to the same picker.
        #expect(rig.router.presented == .categoryPicker(expense.id))
        #expect(rig.continuationRequests == path.expectedContinuationRequests)
        let notification = await rig.notification(for: expense)
        if path.expectsNotification {
            let posted = try #require(notification)
            #expect(rig.route(for: posted) == .categoryPicker(expense.id))
            if let merchant = fixture.merchant { #expect(posted.body.contains(merchant)) }
        } else {
            #expect(notification == nil)
        }
        if let merchant = fixture.merchant { #expect(payment.dialog.contains(merchant)) }

        // Durability: the same file, read through a new stack, holds exactly this pending payment.
        let reopened = try await rig.reopenStore()
        let stored = try await reopened.pending()
        #expect(stored == [expense])
        let persisted = try #require(stored.first)
        #expect(persisted.money == fixture.expectedMoney)
        #expect(persisted.rawAmountText == fixture.expectedRawAmountText)
        #expect(persisted.merchant == fixture.merchant)
        #expect(persisted.source == .automated)
        #expect(persisted.categoryID == nil)

        let cards = try await reopened.cards()
        if let cardName = fixture.cardName {
            let card = try #require(cards.first { $0.id == persisted.cardID })
            #expect(card.walletName == cardName)
        } else {
            #expect(persisted.cardID == nil)
        }
    }

    @Test func aDayOfPaymentsKeepsOneCardPerWalletNameAcrossAReopen() async throws {
        let rig = try await CaptureRig.make(foreground: .active)
        defer { rig.destroy() }
        var captured: [ExpenseSnapshot] = []
        for fixture in WalletFixture.all { captured.append(try await rig.log(fixture).expense) }

        let reopened = try await rig.reopenStore()
        let stored = try await reopened.pending()
        #expect(Set(stored.map(\.id)) == Set(captured.map(\.id)))
        #expect(stored.count == WalletFixture.all.count)

        let walletNames = Set(try await reopened.cards().map(\.walletName))
        #expect(walletNames == ["UBB Visa", "DSK Mastercard", "Revolut"])
    }

    @Test func aCardNamedWithDifferentCaseMatchesTheRegisteredCardAfterAReopen() async throws {
        let rig = try await CaptureRig.make(foreground: .active)
        defer { rig.destroy() }
        let first = try await rig.log(amount: "€1.00", merchant: "Lidl", cardName: "UBB Visa")
        let reopened = try await rig.reopenStore()
        let before = try await reopened.cards().count

        // The reopened store must still match the card, not register a second one.
        let second = try await capture(amount: "€2.00", cardName: " ubb visa ", into: reopened)
        #expect(second.cardID == first.expense.cardID)
        #expect(try await reopened.cards().count == before)
    }

    private func capture(amount: String, cardName: String, into repository: CoreDataRepository) async throws -> ExpenseSnapshot {
        let receipt = try await repository.capture(
            CapturedPaymentInput(amount: amount, merchant: "Lidl", cardName: cardName),
            at: Date(), defaultCurrency: .eur)
        return receipt.expense
    }
}
