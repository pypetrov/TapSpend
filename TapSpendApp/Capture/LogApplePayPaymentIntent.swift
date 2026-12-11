import AppIntents
import ExpenseCore
import Foundation
import UIKit

/// The "Log Apple Pay Payment" action. A Shortcuts Transaction automation passes the Wallet
/// fields as text; all work is done by `CaptureCoordinator`.
///
/// It runs in the app's own process (it is part of the app target, not an extension), in the
/// background first, and may ask to continue in the foreground (iOS 26 `.foreground(.dynamic)`).
struct LogApplePayPaymentIntent: AppIntent {
    static let title: LocalizedStringResource = "Log Apple Pay Payment"
    static let description = IntentDescription(
        "Saves an Apple Pay payment from Wallet as a pending expense and opens TapSpend so you can pick its category.",
        categoryName: "Expenses"
    )

    /// Background by default; the system may bring the app forward when the user allows it.
    static var supportedModes: IntentModes { [.background, .foreground(.dynamic)] }

    @Parameter(title: "Amount")
    var amount: String?

    @Parameter(title: "Merchant")
    var merchant: String?

    @Parameter(title: "Card Name")
    var cardName: String?

    @Parameter(title: "Wallet Label")
    var walletLabel: String?

    init() {}

    init(amount: String?, merchant: String?, cardName: String?, walletLabel: String?) {
        self.amount = amount
        self.merchant = merchant
        self.cardName = cardName
        self.walletLabel = walletLabel
    }

    var input: CapturedPaymentInput {
        CapturedPaymentInput(amount: amount, merchant: merchant, cardName: cardName, walletLabel: walletLabel)
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let coordinator = CaptureCoordinator.live(for: self)
        let outcome = try await coordinator.capture(input)
        return .result(dialog: IntentDialog(stringLiteral: CaptureText(outcome.presentation).dialog))
    }
}

/// Lets the action appear in Shortcuts (and Spotlight) without the user adding it first.
struct TapSpendShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: LogApplePayPaymentIntent(),
            phrases: ["Log a payment in \(.applicationName)"],
            shortTitle: "Log Apple Pay Payment",
            systemImageName: "creditcard"
        )
    }
}

extension CaptureCoordinator {
    /// The coordinator wired to the process-wide session, so the intent uses the same store and
    /// router as the screens however the process was started.
    @MainActor
    static func live(for intent: LogApplePayPaymentIntent) -> CaptureCoordinator {
        let session = AppSession.shared
        return CaptureCoordinator(
            repository: { try await session.repositoryWhenReady() },
            router: session.router,
            foregroundState: {
                if UIApplication.shared.applicationState == .active { return .active }
                return intent.systemContext.currentMode.canContinueInForeground ? .canContinue : .unavailable
            },
            // Ask without a repeat confirmation; a denial or failure throws and falls back.
            continueInForeground: { try await intent.continueInForeground(alwaysConfirm: false) },
            notifier: NotificationClient.live,
            defaultCurrency: {
                CurrencyCode(AppPreferences().defaultCurrencyCode) ?? .eur
            }
        )
    }
}
