import ExpenseCore
import Foundation
import Testing
@testable import TapSpend

/// Requirements 17.1 to 17.3 through the currency settings model.
@MainActor
@Suite("Currency settings model")
struct CurrencySettingsModelTests {
    private let english = Locale(identifier: "en_US")

    @Test func euroIsSelectedUntilTheUserChoosesAnother() async throws {
        let model = CurrencySettingsModel(preferences: TestStore.isolatedPreferences(), locale: english)
        #expect(model.selected == .eur)
    }

    @Test func offersTheSettingsCurrenciesWithANameAndAFormattedExample() async throws {
        let model = CurrencySettingsModel(preferences: TestStore.isolatedPreferences(), locale: english)
        #expect(model.options.map(\.code) == CurrencyMetadata.selectableInSettings)
        let euro = try #require(model.options.first { $0.code == .eur })
        #expect(euro.name == "Euro")
        #expect(euro.example == "€1,234.50")
        let yen = try #require(model.options.first { $0.code == .jpy })
        #expect(yen.example.hasPrefix("¥"))
    }

    @Test func aChoiceIsStoredAndSurvivesANewModel() async throws {
        let preferences = TestStore.isolatedPreferences()
        let model = CurrencySettingsModel(preferences: preferences, locale: english)
        model.select(.usd)
        #expect(model.selected == .usd)
        #expect(preferences.defaultCurrency == .usd)
        #expect(CurrencySettingsModel(preferences: preferences, locale: english).selected == .usd)
    }

    @Test func aStoredCurrencyOutsideTheOfferedListStaysVisible() async throws {
        let preferences = TestStore.isolatedPreferences()
        preferences.defaultCurrencyCode = "SEK"
        let model = CurrencySettingsModel(preferences: preferences, locale: english)
        #expect(model.selected.rawValue == "SEK")
        #expect(model.options.first?.code.rawValue == "SEK")
    }

    @Test func anUnreadableStoredCodeFallsBackToEuro() async throws {
        let preferences = TestStore.isolatedPreferences()
        preferences.defaultCurrencyCode = "not a code"
        #expect(CurrencySettingsModel(preferences: preferences, locale: english).selected == .eur)
    }

    /// Requirements 17.2 and 17.3: the change applies to the next capture only; stored expenses keep their currency.
    @Test func changingTheDefaultAppliesToLaterCapturesAndLeavesStoredExpensesAlone() async throws {
        let fixture = try await CategoryFixture.make()
        defer { fixture.destroy() }
        let model = CurrencySettingsModel(preferences: fixture.preferences, locale: english)
        let input = CapturedPaymentInput(amount: "12.50", merchant: "Lidl", cardName: "UBB")
        let before = try await fixture.repository.capture(input, at: Date(), defaultCurrency: fixture.preferences.defaultCurrency)
        #expect(before.expense.money?.currency == .eur)

        model.select(.usd)
        let after = try await fixture.repository.capture(input, at: Date(), defaultCurrency: fixture.preferences.defaultCurrency)
        #expect(after.expense.money?.currency == .usd)
        #expect(after.expense.money?.amount == before.expense.money?.amount)

        let reloaded = try await fixture.repository.expense(id: before.expense.id)
        #expect(reloaded?.money == before.expense.money)
        #expect(reloaded?.money?.currency == .eur)
    }

    @Test func aCurrencyIndicatorInTheTextStillWinsOverTheDefault() async throws {
        let fixture = try await CategoryFixture.make()
        defer { fixture.destroy() }
        CurrencySettingsModel(preferences: fixture.preferences, locale: english).select(.usd)
        let receipt = try await fixture.repository.capture(
            CapturedPaymentInput(amount: "7,00 лв."), at: Date(), defaultCurrency: fixture.preferences.defaultCurrency
        )
        #expect(receipt.expense.money?.currency == .bgn)
    }
}
