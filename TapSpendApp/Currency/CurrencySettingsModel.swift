import ExpenseCore
import Foundation
import Observation

/// Chooses the default currency: the one used for captures without a currency indicator and for
/// new manual expenses (requirements 17.1 and 17.2). Only the preference changes. Expenses already
/// stored keep their own currency, because each one is saved with it (requirement 17.3).
@MainActor
@Observable
final class CurrencySettingsModel {
    struct Option: Identifiable, Equatable {
        let code: CurrencyCode
        /// The currency's name in the device language, or its code if the system has none.
        let name: String
        /// A sample amount in this currency, formatted for the device locale.
        let example: String
        var id: CurrencyCode { code }
    }

    private(set) var selected: CurrencyCode
    let options: [Option]

    @ObservationIgnored private let preferences: AppPreferences

    init(preferences: AppPreferences, locale: Locale = .current) {
        self.preferences = preferences
        let current = preferences.defaultCurrency
        selected = current
        // A stored currency outside the offered list stays visible, so the selection is never hidden.
        let codes = CurrencyMetadata.selectableInSettings
        let offered = codes.contains(current) ? codes : [current] + codes
        let formatter = MoneyFormatter(locale: locale)
        options = offered.map { code in
            Option(
                code: code,
                name: locale.localizedString(forCurrencyCode: code.rawValue) ?? code.rawValue,
                example: formatter.string(for: Money(amount: Decimal(12345) / 10, currency: code))
            )
        }
    }

    func select(_ code: CurrencyCode) {
        guard code != selected else { return }
        preferences.defaultCurrency = code
        selected = code
    }
}
