import ExpenseCore
import Foundation
import Testing
@testable import TapSpend

/// Requirements 2.6, 3.5, 4.1 to 4.3, 4.5, 4.6, 8.3, 8.4, 17.2 and 17.3 with settings changes made
/// through the screens' view models and read back the way the capture path and picker read them,
/// over one real store, including after a relaunch.
@MainActor
@Suite("Settings integration")
struct SettingsIntegrationTests {
    private let defaults = CategoryCatalog.suggestedDefaultCategoryIDs
    private func id(_ key: String) -> UUID { CategoryCatalog.category(forKey: key)!.id }
    private func money(_ amount: String, _ currency: CurrencyCode) -> Money {
        Money(amount: Decimal(string: amount, locale: Locale(identifier: "en_US_POSIX"))!, currency: currency)
    }

    // MARK: Quick sets reach the picker

    @Test func quickSetEditsReachThePickerForCardsWithAndWithoutAnOverride() async throws {
        let rig = try await CaptureRig.make()
        defer { rig.destroy() }
        let overridden = try await rig.log(merchant: "Lidl", cardName: "UBB Visa").expense
        let plain = try await rig.log(merchant: "Billa", cardName: "DSK Mastercard").expense
        let withoutCard = try await rig.log(merchant: "Kiosk", cardName: nil).expense
        let everyone = [overridden, plain, withoutCard]
        for payment in everyone { #expect(try await rig.pickerCategories(for: payment) == defaults) }

        // The default set changes: every payment without its own set follows it at once.
        await rig.quickSetEditor(for: .defaultSet).toggle(id("pets"))
        let widened = defaults + [id("pets")]
        for payment in everyone { #expect(try await rig.pickerCategories(for: payment) == widened) }

        // One card gets its own set, which starts as a copy of the default and then diverges.
        let cardID = try #require(overridden.cardID)
        let cardEditor = await rig.quickSetEditor(for: .card(cardID))
        await cardEditor.createOverride()
        await cardEditor.toggle(id("fuel"))
        #expect(try await rig.pickerCategories(for: overridden) == widened + [id("fuel")])
        for payment in [plain, withoutCard] { #expect(try await rig.pickerCategories(for: payment) == widened) }

        // A later default change leaves the card's own set alone.
        await rig.quickSetEditor(for: .defaultSet).toggle(defaults[0])
        #expect(try await rig.pickerCategories(for: overridden) == widened + [id("fuel")])
        for payment in [plain, withoutCard] { #expect(try await rig.pickerCategories(for: payment) == Array(widened.dropFirst())) }

        // Resetting deletes the card's set, and it follows the default again, also after a relaunch.
        await cardEditor.reset()
        try await rig.relaunch()
        for payment in everyone { #expect(try await rig.pickerCategories(for: payment) == Array(widened.dropFirst())) }
    }

    @Test func archivingACategoryRemovesItFromEveryPickerSetButKeepsItOnItsExpenses() async throws {
        let rig = try await CaptureRig.make()
        defer { rig.destroy() }
        let pets = id("pets")
        let onlyPets = try await rig.log(merchant: "Zoo", cardName: "UBB Visa").expense
        let followsDefault = try await rig.log(merchant: "Billa", cardName: nil).expense
        let quickSets = try #require(rig.dependencies.quickSets)
        _ = try await quickSets.applyQuickSet(.add(categoryID: pets, to: .defaultSet), at: Date())
        let cardID = try #require(onlyPets.cardID)
        _ = try await quickSets.applyQuickSet(.add(categoryID: pets, to: .card(cardID)), at: Date())
        try await rig.repository.assign(categoryID: pets, to: followsDefault.id, at: Date())
        #expect(try await rig.pickerCategories(for: onlyPets) == [pets])

        try await rig.dependencies.categories!.archiveCategory(id: pets, at: Date())

        // The card's set held only Pets, so it is deleted and the card shows the default set.
        #expect(try await rig.pickerCategories(for: onlyPets) == defaults)
        #expect(try await rig.pickerCategories(for: followsDefault) == defaults)
        let cardSets = try await quickSets.quickSets().cardCategoryIDs
        #expect(cardSets[cardID] == nil)
        // The expense keeps its category, which is now archived.
        let kept = try #require(try await rig.repository.expense(id: followsDefault.id))
        let category = try #require(try await quickSets.categories().first { $0.id == kept.categoryID })
        #expect(category.id == pets)
        #expect(category.isArchived)
    }

    // MARK: Cards

    @Test func aCaptureWithTheWalletNameStillLinksToACardAfterItsDisplayNameAndColorChanged() async throws {
        let rig = try await CaptureRig.make()
        defer { rig.destroy() }
        let first = try await rig.log(merchant: "Lidl", cardName: "UBB Visa").expense
        let card = try #require(try await rig.cards().first)
        let form = CardFormModel(store: rig.dependencies.cards!, mode: .edit(card))
        await form.load()
        form.displayName = "Daily card"
        form.colorToken = "red"
        #expect(await form.save())

        let second = try await rig.log(merchant: "Billa", cardName: "  ubb   VISA ").expense
        #expect(second.cardID == first.cardID)
        let cards = try await rig.cards()
        #expect(cards.count == 1)
        #expect(cards.first?.walletName == "UBB Visa")
        #expect(cards.first?.displayName == "Daily card")
        #expect(cards.first?.colorToken == "red")
    }

    @Test func aDisplayNameThatEqualsAnotherWalletNameDoesNotChangeWhichCardACaptureMatches() async throws {
        let rig = try await CaptureRig.make()
        defer { rig.destroy() }
        let ubb = try await rig.log(merchant: "Lidl", cardName: "UBB Visa").expense
        let card = try #require(try await rig.cards().first)
        let form = CardFormModel(store: rig.dependencies.cards!, mode: .edit(card))
        await form.load()
        form.displayName = "Revolut"
        #expect(await form.save())

        let revolut = try await rig.log(merchant: "Cafe", cardName: "Revolut").expense
        #expect(revolut.cardID != ubb.cardID)
        #expect(try await rig.cards().count == 2)
    }

    // MARK: Currency

    @Test func changingTheDefaultCurrencyAffectsOnlyLaterCapturesAndNeverStoredAmounts() async throws {
        let rig = try await CaptureRig.make()
        defer { rig.destroy() }
        let before = try await rig.log(amount: "12.50", merchant: "Lidl").expense
        #expect(before.money == money("12.50", .eur))

        CurrencySettingsModel(preferences: rig.preferences).select(.usd)
        try await rig.relaunch()

        let after = try await rig.log(amount: "12.50", merchant: "Billa").expense
        let indicated = try await rig.log(amount: "7,00 лв.", merchant: "Kiosk").expense
        #expect(after.money == money("12.50", .usd))
        #expect(indicated.money == money("7.00", .bgn))
        let stored = try #require(try await rig.repository.expense(id: before.id))
        #expect(stored.money == money("12.50", .eur))
    }
}
