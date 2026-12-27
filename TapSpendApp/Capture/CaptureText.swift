import ExpenseCore
import Foundation

/// Localized wording for a captured payment. All text lives in `Localizable.xcstrings` (requirement 17.6).
struct CaptureText: Sendable {
    let presentation: CapturePresentation

    init(_ presentation: CapturePresentation) { self.presentation = presentation }

    var amount: String {
        switch presentation.amount {
        case .formatted(let text): text
        case .needsReview: String(localized: "capture.amount.needsReview")
        }
    }

    var merchant: String {
        switch presentation.merchant {
        case .named(let text): text
        case .unknown: String(localized: "capture.merchant.unknown")
        }
    }

    var card: String {
        switch presentation.card {
        case .named(let text): text
        case .none: String(localized: "capture.card.none")
        }
    }

    /// Intent result dialog stating the formatted amount and merchant (requirement 6.9).
    var dialog: String {
        String(format: String(localized: "capture.dialog.format"), amount, merchant)
    }

    var notificationTitle: String {
        String(localized: "capture.notification.title")
    }

    /// Notification body showing amount, merchant and card (requirement 9.2).
    var notificationBody: String {
        String(format: String(localized: "capture.notification.body.format"), amount, merchant, card)
    }

    /// The notification button that opens the category picker (requirement 35.4).
    static var chooseActionTitle: String { String(localized: "capture.notification.action.choose") }
    /// Every catalog key this type reads, for the catalog-completeness test.
    static let catalogKeys = [
        "capture.amount.needsReview", "capture.merchant.unknown", "capture.card.none",
        "capture.dialog.format", "capture.notification.title", "capture.notification.body.format",
        "capture.error.storeUnavailable", "capture.error.saveFailed", "capture.notification.action.choose",
    ]
}
