import Foundation
import Testing
@testable import TapSpend

@Suite("Card text")
struct CardTextTests {
    @Test func everyCatalogKeyResolvesToRealText() {
        for key in CardText.catalogKeys {
            let value = Bundle.main.localizedString(forKey: key, value: "MISSING", table: nil)
            #expect(value != "MISSING" && value != key, "\(key)")
        }
    }

    @Test func paymentsAreCountedInSingularAndPlural() {
        #expect(CardText.payments(0) == "0 payments")
        #expect(CardText.payments(1) == "1 payment")
        #expect(CardText.payments(12) == "12 payments")
    }

    @Test func theMergeMessageNamesOneWalletNameOrCountsSeveral() {
        #expect(CardText.mergeMessage(paymentCount: 12, walletNames: ["Debit Mastercard"], targetName: "UBB")
            == "Move 12 payments and the Wallet name “Debit Mastercard” to UBB?")
        #expect(CardText.mergeMessage(paymentCount: 1, walletNames: ["A", "B"], targetName: "UBB")
            == "Move 1 payment and 2 Wallet names to UBB?")
    }

    @Test func aRowDetailListsTheWalletNamesAndThePaymentCount() {
        #expect(CardText.rowDetail(walletNames: ["Debit Mastercard", "UBB Visa"], paymentCount: 2)
            == "Debit Mastercard, UBB Visa, 2 payments")
    }
}
