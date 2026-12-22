import ExpenseCore
import Foundation
import Testing
@testable import TapSpend
/// Requirements 12.1 to 12.7, 17.2 and 17.4 through the manual expense form's model, on a real store.
@MainActor
@Suite("Expense form model")
struct ExpenseFormModelTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private var food: UUID { CategoryCatalog.category(forKey: "food")!.id }
    private func withFixture(_ body: (CategoryFixture) async throws -> Void) async throws {
        let fixture = try await CategoryFixture.make()
        defer { fixture.destroy() }
        try await body(fixture)
    }
    private func makeModel(
        _ fixture: CategoryFixture, mode: ExpenseFormModel.Mode = .add, currency: CurrencyCode = .eur,
        locale: String = "en_US", at date: Date? = nil
    ) -> ExpenseFormModel {
        let clock = date ?? now
        return ExpenseFormModel(
            store: LiveExpenseFormStore(expenses: fixture.repository, catalog: fixture.repository),
            mode: mode, defaultCurrency: currency, now: { clock }, locale: Locale(identifier: locale)
        )
    }
    /// Waits until the model has loaded its lists (and the expense, when editing).
    private func loaded(_ model: ExpenseFormModel) async -> Bool {
        await eventually { model.phase != .loading && !model.categories.isEmpty }
    }
    /// Runs `body` while the model follows the store, and stops it before the store is deleted.
    private func following(_ model: ExpenseFormModel, _ body: () async throws -> Void) async throws {
        try await observing({ await model.observe() }, during: {
            let isLoaded = await loaded(model)
            #expect(isLoaded)
            try await body()
        })
    }
    private func money(_ text: String, _ currency: CurrencyCode = .eur) -> Money {
        Money(amount: DecimalCodec.decode(text)!, currency: currency)
    }
    /// An expense stored directly, for the edit and delete tests to start from.
    @discardableResult
    private func seed(_ fixture: CategoryFixture, amount: String = "12.50", currency: CurrencyCode = .eur,
                      category: UUID? = nil, merchant: String? = "Lidl") async throws -> ExpenseSnapshot {
        let draft = ExpenseDraft(money: money(amount, currency), merchant: merchant, categoryID: category ?? food, paymentDate: now)
        return try await fixture.repository.saveManual(draft, at: now)
    }
    private func stored(_ fixture: CategoryFixture) async throws -> [ExpenseSnapshot] {
        try await fixture.repository.query(ExpenseQuery())
    }
    // MARK: Defaults (requirements 12.2 and 17.2)
    @Test func aNewFormStartsWithTheCurrentTimeAndTheDefaultCurrency() async throws {
        try await withFixture { fixture in
            let model = makeModel(fixture, currency: .bgn)
            #expect(model.fields.paymentDate == now)
            #expect(model.fields.currency == .bgn)
            #expect(model.fields.amountText.isEmpty)
            #expect(model.fields.categoryID == nil && model.fields.cardID == nil)
            #expect(model.fields.merchant.isEmpty && model.fields.note.isEmpty)
            #expect(!model.canSave)
        }
    }
    @Test func changingTheDefaultCurrencyAppliesToNewFormsOnly() async throws {
        try await withFixture { fixture in
            let first = makeModel(fixture, currency: fixture.preferences.defaultCurrency)
            try await following(first) {
                first.fields.amountText = "10"
                first.fields.categoryID = food
                #expect(await first.save())
            }
            fixture.preferences.defaultCurrency = .usd
            let second = makeModel(fixture, currency: fixture.preferences.defaultCurrency)
            #expect(second.fields.currency == .usd)
            let after = try await stored(fixture)
            #expect(after.map { $0.money?.currency } == [.eur])
        }
    }
    // MARK: Amount (requirements 12.3 and 17.4)
    struct LocaleCase: Sendable, CustomTestStringConvertible {
        let text: String
        let locale: String
        let preview: String
        var testDescription: String { "\(text) in \(locale)" }
    }
    @Test(arguments: [
        LocaleCase(text: "12,50", locale: "bg_BG", preview: "12,50"),
        LocaleCase(text: "12,50", locale: "de_DE", preview: "12,50"),
        LocaleCase(text: "12.50", locale: "en_US", preview: "12.50"),
    ])
    func theAmountIsReadAsAnExactDecimalWhateverTheLocale(_ example: LocaleCase) async throws {
        try await withFixture { fixture in
            let model = makeModel(fixture, locale: example.locale)
            model.fields.amountText = example.text
            #expect(model.amountCheck == .success(money("12.5")))
            let preview = try #require(model.amountPreview)
            #expect(preview.contains(example.preview), "\(preview)")
            #expect(model.amountMessage == nil)
        }
    }
    @Test func aLargeAmountWithCentsKeepsEveryDigit() async throws {
        try await withFixture { fixture in
            let model = makeModel(fixture)
            model.fields.amountText = "1 234 567,89"
            #expect(model.amountCheck == .success(money("1234567.89")))
            model.fields.currency = .jpy
            model.fields.amountText = "1500"
            #expect(model.amountCheck == .success(money("1500", .jpy)))
        }
    }
    @Test(arguments: ["", "   ", "0", "0,00", "-5", "(5)", "abc", "12.5.5"])
    func anAmountThatIsNotGreaterThanZeroIsRejectedWithAMessage(_ text: String) async throws {
        try await withFixture { fixture in
            let model = makeModel(fixture)
            model.fields.amountText = text
            model.fields.categoryID = food
            #expect(!model.canSave)
            #expect(!(await model.save()))
            let issue = try #require(model.blockingIssue)
            #expect(model.saveMessage == issue.message)
            #expect(!issue.message.isEmpty)
            let afterwards = try await stored(fixture)
            #expect(afterwards.isEmpty)
        }
    }
    @Test func theAmountMessageNamesTheProblemOnceSomethingIsTyped() async throws {
        try await withFixture { fixture in
            let model = makeModel(fixture)
            #expect(model.amountMessage == nil)
            model.fields.amountText = "0"
            #expect(model.amountMessage == AmountEntry.Issue.notPositive.message)
            model.fields.amountText = "x"
            #expect(model.amountMessage == AmountEntry.Issue.unreadable.message)
        }
    }
    @Test func anAmountInAnotherCurrencyThanTheMenuIsRefused() async throws {
        try await withFixture { fixture in
            let model = makeModel(fixture, currency: .eur)
            model.fields.amountText = "5 лв"
            #expect(model.amountCheck == .failure(.amountCurrencyMismatch))
            model.fields.currency = .bgn
            #expect(model.amountCheck == .success(money("5", .bgn)))
        }
    }
    // MARK: Category (requirement 12.4)
    @Test func aCategoryIsRequired() async throws {
        try await withFixture { fixture in
            let model = makeModel(fixture)
            model.fields.amountText = "5"
            #expect(model.blockingIssue == .categoryRequired)
            #expect(model.categoryMessage == ExpenseFormIssue.categoryRequired.message)
            #expect(!model.canSave)
            #expect(!(await model.save()))
            #expect(model.saveMessage == ExpenseFormIssue.categoryRequired.message)
            let afterwards = try await stored(fixture)
            #expect(afterwards.isEmpty)
        }
    }
    @Test func theCategoryListFollowsTheStoreAndOffersOnlyActiveCategories() async throws {
        try await withFixture { fixture in
            let model = makeModel(fixture)
            try await following(model) {
                let added = try await fixture.repository.addCategory(name: "Pizza", symbolName: "fork.knife", colorToken: "red")
                let appeared = await eventually { model.selectableCategories.contains { $0.id == added.id } }
                #expect(appeared)
                try await fixture.repository.archiveCategory(id: added.id)
                let gone = await eventually { !model.selectableCategories.contains { $0.id == added.id } }
                #expect(gone)
                // An archived category is rejected for a new expense, even if it was picked before it was archived.
                model.fields.amountText = "5"
                model.fields.categoryID = added.id
                #expect(model.blockingIssue == .categoryNotActive)
                #expect(!(await model.save()))
                let afterwards = try await stored(fixture)
                #expect(afterwards.isEmpty)
            }
        }
    }
    @Test func theCardListFollowsTheStore() async throws {
        try await withFixture { fixture in
            let model = makeModel(fixture)
            try await following(model) {
                let card = try await fixture.repository.seedCard(walletName: "UBB Visa")
                let appeared = await eventually { model.cards.map(\.id) == [card.id] }
                #expect(appeared)
            }
        }
    }
    // MARK: Save (requirement 12.1)
    @Test func savingStoresEveryFieldAsAManualExpense() async throws {
        try await withFixture { fixture in
            let card = try await fixture.repository.seedCard(walletName: "UBB Visa")
            let paid = now.addingTimeInterval(-86_400)
            let model = makeModel(fixture, currency: .eur)
            try await following(model) {
                model.fields.amountText = "12,50"
                model.fields.currency = .usd
                model.fields.categoryID = food
                model.fields.paymentDate = paid
                model.fields.cardID = card.id
                model.fields.merchant = "  Lidl  "
                model.fields.note = "Birthday cake"
                #expect(model.canSave)
                #expect(await model.save())
            }
            let all = try await stored(fixture)
            let only = try #require(all.first)
            #expect(only.money == money("12.5", .usd))
            #expect(only.categoryID == food)
            #expect(only.paymentDate == paid)
            #expect(only.cardID == card.id)
            #expect(only.merchant == "Lidl")
            #expect(only.note == "Birthday cake")
            #expect(only.source == .manual)
            #expect(only.createdAt == now && only.modifiedAt == now)
            #expect(only.categorizedAt == now)
        }
    }
    @Test func cardMerchantAndNoteAreOptional() async throws {
        try await withFixture { fixture in
            let model = makeModel(fixture)
            try await following(model) {
                model.fields.amountText = "3"
                model.fields.categoryID = food
                model.fields.merchant = "   "
                #expect(await model.save())
            }
            let all = try await stored(fixture)
            let only = try #require(all.first)
            #expect(only.cardID == nil && only.merchant == nil && only.note == nil)
        }
    }
    // MARK: Edit (requirement 12.5)
    @Test func editingShowsTheStoredValuesInTheDeviceFormat() async throws {
        try await withFixture { fixture in
            let stored = try await seed(fixture, amount: "12.50", currency: .usd)
            let model = makeModel(fixture, mode: .edit(stored.id), locale: "de_DE")
            try await following(model) {
                #expect(model.phase == .ready)
                #expect(model.fields.amountText == "12,50")
                #expect(model.fields.currency == .usd)
                #expect(model.fields.merchant == "Lidl")
                #expect(model.fields.categoryID == food)
                #expect(model.fields.paymentDate == now)
                #expect(!model.hasUnsavedChanges)
            }
        }
    }
    @Test func savingAnEditUpdatesTheExpenseAndKeepsItsIdentity() async throws {
        try await withFixture { fixture in
            let original = try await seed(fixture)
            let later = now.addingTimeInterval(3_600)
            let model = makeModel(fixture, mode: .edit(original.id), currency: .gbp, at: later)
            try await following(model) {
                let card = try await fixture.repository.seedCard(walletName: "Revolut")
                model.fields.amountText = "20,75"
                model.fields.currency = .bgn
                model.fields.merchant = "Kaufland"
                model.fields.note = "Weekly shop"
                model.fields.cardID = card.id
                #expect(await model.save())
                let all = try await stored(fixture)
                #expect(all.count == 1)
                let changed = try #require(all.first)
                #expect(changed.id == original.id)
                #expect(changed.money == money("20.75", .bgn))
                #expect(changed.merchant == "Kaufland" && changed.note == "Weekly shop" && changed.cardID == card.id)
                #expect(changed.modifiedAt == later)
                #expect(changed.createdAt == original.createdAt)
                // The category did not change, so it keeps the time it was filed.
                #expect(changed.categorizedAt == original.categorizedAt)
            }
        }
    }
    @Test func anEditedExpenseKeepsItsArchivedCategoryButNoOtherArchivedOneIsOffered() async throws {
        try await withFixture { fixture in
            let pizza = try await fixture.repository.addCategory(name: "Pizza", symbolName: "fork.knife", colorToken: "red")
            let other = try await fixture.repository.addCategory(name: "Pasta", symbolName: "fork.knife", colorToken: "red")
            let original = try await seed(fixture, category: pizza.id)
            try await fixture.repository.archiveCategory(id: pizza.id)
            try await fixture.repository.archiveCategory(id: other.id)
            let model = makeModel(fixture, mode: .edit(original.id))
            try await following(model) {
                let offered = model.selectableCategories.map(\.id)
                #expect(offered.contains(pizza.id) && !offered.contains(other.id))
                #expect(model.categoryCheck == .success(pizza.id))
                model.fields.merchant = "Pizzeria"
                #expect(await model.save())
                model.fields.categoryID = other.id
                #expect(model.blockingIssue == .categoryNotActive)
            }
        }
    }
    @Test func anExpenseInACurrencyTheMenuDoesNotOfferStillShowsIt() async throws {
        try await withFixture { fixture in
            let original = try await seed(fixture, currency: CurrencyCode("AED")!)
            let model = makeModel(fixture, mode: .edit(original.id))
            try await following(model) {
                #expect(model.currencyOptions.first == CurrencyCode("AED"))
                #expect(model.fields.currency == CurrencyCode("AED"))
            }
        }
    }
    @Test func editingAnExpenseThatNoLongerExistsSaysSo() async throws {
        try await withFixture { fixture in
            let model = makeModel(fixture, mode: .edit(UUID()))
            try await following(model) {
                #expect(model.phase == .notFound)
                #expect(!model.canSave)
            }
        }
    }
    // MARK: Unsaved changes
    @Test func unsavedChangesAreDetectedAndClearedBySaving() async throws {
        try await withFixture { fixture in
            let model = makeModel(fixture)
            #expect(!model.hasUnsavedChanges)
            model.fields.amountText = "5"
            #expect(model.hasUnsavedChanges)
            model.fields.amountText = ""
            #expect(!model.hasUnsavedChanges)
            try await following(model) {
                model.fields.amountText = "5"
                model.fields.categoryID = food
                #expect(await model.save())
                #expect(!model.hasUnsavedChanges)
            }
        }
    }
    @Test func changingAnEditedFieldIsAnUnsavedChangeUntilItIsChangedBack() async throws {
        try await withFixture { fixture in
            let original = try await seed(fixture)
            let model = makeModel(fixture, mode: .edit(original.id))
            try await following(model) {
                model.fields.note = "x"
                #expect(model.hasUnsavedChanges)
                model.fields.note = ""
                #expect(!model.hasUnsavedChanges)
            }
        }
    }
    // MARK: Delete (requirement 12.6)
    @Test func deletingRemovesTheExpense() async throws {
        try await withFixture { fixture in
            let keep = try await seed(fixture, merchant: "Keep")
            let drop = try await seed(fixture, merchant: "Drop")
            let model = makeModel(fixture, mode: .edit(drop.id))
            try await following(model) {
                #expect(await model.delete())
                let remaining = try await stored(fixture)
                #expect(remaining.map(\.id) == [keep.id])
                // Already gone counts as deleted.
                #expect(await model.delete())
            }
        }
    }
    @Test func aNewFormHasNothingToDelete() async throws {
        try await withFixture { fixture in
            let model = makeModel(fixture)
            #expect(!(await model.delete()))
        }
    }
    // MARK: Pending payments keep the badge and notification consistent
    @Test func filingAPendingPaymentThroughTheFormRemovesItsNotificationAndLowersTheBadge() async throws {
        let rig = try await CaptureRig.make(foreground: .unavailable)
        defer { rig.destroy() }
        let payment = try await rig.log()
        let model = ExpenseFormModel(
            store: LiveExpenseFormStore(dependencies: rig.dependencies), mode: .edit(payment.expense.id), defaultCurrency: .eur)
        try await following(model) {
            model.fields.categoryID = rig.someCategoryID
            #expect(await model.save())
        }
        #expect(await rig.notification(for: payment.expense) == nil)
        #expect(await rig.center.badges == [1, 0])
        let stillPending = try await rig.pending()
        #expect(stillPending.isEmpty)
    }
    @Test func deletingAPendingPaymentThroughTheFormRemovesItsNotificationAndLowersTheBadge() async throws {
        let rig = try await CaptureRig.make(foreground: .unavailable)
        defer { rig.destroy() }
        let payment = try await rig.log()
        let model = ExpenseFormModel(
            store: LiveExpenseFormStore(dependencies: rig.dependencies), mode: .edit(payment.expense.id), defaultCurrency: .eur)
        try await following(model) {
            #expect(await model.delete())
        }
        #expect(await rig.notification(for: payment.expense) == nil)
        #expect(await rig.center.badges == [1, 0])
        let remaining = try await rig.repository.expense(id: payment.expense.id)
        #expect(remaining == nil)
    }
    // MARK: Messages
    @Test func everyIssueHasAMessage() {
        let issues: [ExpenseFormIssue] = [
            .amount(.empty), .amount(.notPositive), .amount(.unreadable), .amountCurrencyMismatch,
            .categoryRequired, .categoryNotActive, .notFound, .storageFailed,
        ]
        let messages = issues.map(\.message)
        #expect(messages.allSatisfy { !$0.isEmpty && !$0.hasPrefix("expense.") && !$0.hasPrefix("amount.") })
        #expect(Set(messages).count == messages.count)
    }
    @Test func everyKeyTheFormReadsResolvesToRealText() {
        let form = [
            "addTitle", "editTitle", "cancel", "save", "amount", "currency", "category", "category.archived", "date", "card",
            "card.none", "merchant", "note", "discard.title", "discard.action", "discard.keepEditing", "delete", "delete.title",
            "delete.message", "delete.action", "delete.cancel", "notFound.title", "notFound.detail", "failed.title", "failed.retry",
        ].map { "expense.form.\($0)" }
        let issues = ["currencyMismatch", "categoryRequired", "categoryNotActive", "notFound", "storageFailed"].map { "expense.issue.\($0)" }
        for key in form + issues {
            let value = Bundle.main.localizedString(forKey: key, value: "MISSING", table: nil)
            #expect(value != "MISSING" && value != key, "\(key)")
        }
    }
    @Test func repositoryErrorsMapToTheMatchingIssue() {
        #expect(ExpenseFormIssue(RepositoryError.invalidAmount) == .amount(.notPositive))
        #expect(ExpenseFormIssue(RepositoryError.categoryRequired) == .categoryRequired)
        #expect(ExpenseFormIssue(RepositoryError.categoryNotActive) == .categoryNotActive)
        #expect(ExpenseFormIssue(RepositoryError.notFound) == .notFound)
        #expect(ExpenseFormIssue(TestFailure()) == .storageFailed)
    }
}
