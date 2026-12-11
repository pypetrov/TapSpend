import ExpenseCore
import Foundation
import Testing
@testable import TapSpend

@Suite("Capture text and diagnostics")
struct CaptureTextTests {
    private let us = MoneyFormatter(locale: Locale(identifier: "en_US"))

    private func text(money: Money?, merchant: String?, card: String?) -> CaptureText {
        CaptureText(CapturePresentation(money: money, merchant: merchant, cardName: card, formatter: us))
    }

    @Test func everyCatalogKeyResolvesToRealText() {
        for key in CaptureText.catalogKeys {
            let value = Bundle.main.localizedString(forKey: key, value: "MISSING", table: nil)
            #expect(value != "MISSING" && value != key, "\(key)")
        }
    }

    @Test func dialogStatesAmountAndMerchant() {
        let t = text(money: Money(amount: Decimal(string: "12.5")!, currency: .eur), merchant: "Lidl", card: "UBB")
        #expect(t.dialog == "Logged €12.50 at Lidl")
        #expect(t.notificationBody == "€12.50 · Lidl · UBB")
    }

    @Test func missingValuesUsePlaceholders() {
        let t = text(money: nil, merchant: " ", card: nil)
        #expect(t.dialog == "Logged Amount needs review at Unknown merchant")
        #expect(t.notificationBody == "Amount needs review · Unknown merchant · No card")
    }

    @Test func dialogAndNotificationShowTheSameFormattedAmount() {
        let money = Money(amount: Decimal(string: "1234.5")!, currency: .usd)
        let t = text(money: money, merchant: "Shop", card: "Card")
        #expect(t.dialog.contains(t.amount))
        #expect(t.notificationBody.contains(t.amount))
    }

    @Test func loggingEveryEventDoesNotCrash() {
        for event: DiagnosticEvent in [.storeOpenFailed(code: 1), .storeSaveFailed(code: 2),
                                       .captureSaved(hasAmount: true, hasMerchant: false, hasCard: true),
                                       .foregroundUnavailable, .notificationPostFailed(code: 3), .staleNotificationOpened] {
            AppLog.record(event)
        }
    }
}
