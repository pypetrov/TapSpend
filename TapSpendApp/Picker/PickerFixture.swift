import ExpenseCore
import Foundation
import OSLog
import Observation
/// Debug-only test data for the UI tests: `-tapspend.uiTest.pickerFixture <scenario>` stores a
/// deterministic pending payment after launch and opens the category picker for it, the way the
/// capture intent does. A Release build ignores the argument (see `UITestLaunch`).
///
/// Scenarios: `oneTile`, `fourTiles` and `sevenTiles` (`sevenTiles` is six quick categories
/// plus a suggestion outside them), `missingCard`, `missingAmount` and `duplicate`, and
/// `severalPending`: four pending payments (see `otherPending`), the newest of which opens.
/// `unreadableAmount` opens a payment whose amount text cannot be read (see `unreadableAmountText`).
/// `missingAmountAndCard` opens a payment with neither an amount nor a card. `editFiled` stores a
/// payment already filed under Food and opens its manual expense form (there is no history screen
/// yet), for the edit and delete UI tests.
enum PickerFixture {
    static let argumentKey = "tapspend.uiTest.pickerFixture"
    /// The card the payment is linked to, and its display name.
    static let cardName = "Revolut Visa"
    static let amountText = "12.50"
    static let merchant = "Costa Coffee"
    /// What the `unreadableAmount` scenario says Wallet sent: text with no number.
    static let unreadableAmountText = "twelve euros"
    private static let log = Logger(subsystem: "com.ppetrov.tapspend", category: "PickerFixture")
    /// What the fixture is doing, or why it failed. Shown by `PickerFixtureDiagnostics`.
    @MainActor
    @Observable
    final class Report {
        /// The step the fixture is on, so a step that never returns is visible too.
        var stage = "starting"
        private(set) var error: String?
        private(set) var isFinished = false
        func fail(_ message: String) {
            error = message
            PickerFixture.log.error("Picker fixture failed: \(message, privacy: .public)")
        }
        func finish() { isFinished = true }
    }
    #if DEBUG
    /// A payment `severalPending` leaves pending, stored this long before the one that opens.
    struct OtherPending {
        let merchant: String
        let amount: String?
        let card: String?
        let hoursAgo: Double
    }
    /// Oldest first: one with a card, one with no card and one with no amount.
    static let otherPending = [
        OtherPending(merchant: "Lidl", amount: "8.40", card: cardName, hoursAgo: 2),
        OtherPending(merchant: "Shell", amount: "45.00", card: nil, hoursAgo: 1.5),
        OtherPending(merchant: "Kaufland", amount: nil, card: cardName, hoursAgo: 1),
    ]
    /// What one scenario stores. Every payment other than the one opened is already filed, so the
    /// opened payment is the only pending one.
    struct Scenario: Equatable {
        /// The card's quick categories, by built-in key. Ignored when the payment has no card.
        var quickKeys = ["groceries", "food", "coffee", "transport"]
        /// The category an earlier payment at the same merchant was filed under.
        var suggestionKey: String? = "coffee"
        var merchant = PickerFixture.merchant
        var hasCard = true
        var hasAmount = true
        /// Amount text Wallet could send that cannot be read; used instead of the valid amount when set.
        var unreadableAmountText: String?
        var hasDuplicate = false
        /// Also leaves the payments in `otherPending` pending, older than the one that opens.
        var hasSeveralPending = false
        /// The category the opened payment is filed under at once; nil leaves it pending.
        var openedFileKey: String?
        /// Opens the payment in the manual expense form instead of the category picker.
        var opensEditor = false
        /// Where the opened payment is shown.
        func route(for expenseID: UUID) -> AppRoute { opensEditor ? .editExpense(expenseID) : .categoryPicker(expenseID) }
        static func named(_ name: String) -> Scenario? {
            switch name {
            case "oneTile": Scenario(quickKeys: ["coffee"])
            case "fourTiles": Scenario()
            case "sevenTiles": Scenario(
                quickKeys: ["groceries", "food", "coffee", "transport", "fuel", "entertainment"],
                suggestionKey: "subscriptions", merchant: "Netflix")
            case "missingCard": Scenario(hasCard: false)
            case "missingAmount": Scenario(hasAmount: false)
            case "duplicate": Scenario(hasDuplicate: true)
            case "severalPending": Scenario(hasSeveralPending: true)
            case "unreadableAmount": Scenario(unreadableAmountText: PickerFixture.unreadableAmountText)
            case "missingAmountAndCard": Scenario(hasCard: false, hasAmount: false)
            case "editFiled": Scenario(suggestionKey: nil, merchant: "Edit Cafe", openedFileKey: "food", opensEditor: true)
            default: nil
            }
        }
    }
    #endif
    /// Stores the requested scenario and opens its picker. Does nothing without the launch argument
    /// or in a Release build. A failure is never silent: it goes to `report`, which the shell shows
    /// on screen for the UI tests (see `PickerFixtureDiagnostics`), and to the log.
    @MainActor
    static func openIfRequested(on router: AppRouter, dependencies: AppDependencies, report: Report) async {
        #if DEBUG
        guard let name = requestedName else {
            report.finish()
            return
        }
        guard let scenario = Scenario.named(name) else {
            report.fail("Unknown picker scenario \(name)")
            return
        }
        do {
            let expenseID = try await seed(scenario, in: dependencies, report: report)
            report.stage = "opening the payment"
            let route = scenario.route(for: expenseID)
            await router.open(route)
            // The router opens nothing when the payment cannot be found; say so instead of staying on Home.
            if router.presented != route { report.fail("The router did not present payment \(expenseID)") }
            else { report.finish() }
        } catch {
            report.fail("\(report.stage): \(error)")
        }
        #endif
    }
    #if DEBUG
    /// The word after `-tapspend.uiTest.pickerFixture`, read from the raw arguments rather than
    /// through UserDefaults, which parses argument values as property lists.
    private static var requestedName: String? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-" + argumentKey), index + 1 < arguments.count else { return nil }
        return arguments[index + 1]
    }
    enum FixtureError: Error { case noStore }
    /// Stores `scenario`'s payments and returns the id of the one to open (pending unless `openedFileKey` files it). Internal so unit
    /// tests can run the same data the UI tests open.
    @MainActor
    static func seed(_ scenario: Scenario, in dependencies: AppDependencies, report: Report) async throws -> UUID {
        // The store itself, not `dependencies.repository`: that one also posts notifications and
        // updates the badge, which is the app's behavior, not test data, and each of those waits on
        // the system notification center.
        guard let controller = dependencies.controller else { throw FixtureError.noStore }
        let repository = CoreDataRepository(controller: controller, preferences: dependencies.preferences)
        let currency = dependencies.preferences.defaultCurrency
        let now = Date()
        func capture(_ amount: String?, _ merchant: String?, card: String?, at date: Date, fileAs key: String?) async throws -> ExpenseSnapshot {
            let input = CapturedPaymentInput(amount: amount, merchant: merchant, cardName: card)
            report.stage = "capturing \(merchant ?? "a payment")"
            let expense = try await repository.capture(input, at: date, defaultCurrency: currency).expense
            if let key, let category = CategoryCatalog.category(forKey: key) {
                report.stage = "filing \(merchant ?? "a payment") as \(key)"
                try await repository.assign(categoryID: category.id, to: expense.id, at: date)
            }
            return expense
        }
        report.stage = "storing earlier payments"
        // Earlier, filed payments: the card (with a color and its quick set), a second card for the
        // card menu, and the history the suggestion comes from.
        let hour: TimeInterval = 3_600
        let earlier = try await capture("5.00", "Bakery", card: cardName, at: now.addingTimeInterval(-4 * hour), fileAs: "food")
        _ = try await capture("7.00", "Bakery", card: "UBB Mastercard", at: now.addingTimeInterval(-4 * hour), fileAs: "food")
        report.stage = "setting the card color and quick set"
        if let cardID = earlier.cardID {
            try await dependencies.cards?.recolorCard(id: cardID, colorToken: "purple", at: now)
            for key in scenario.quickKeys {
                guard let category = CategoryCatalog.category(forKey: key) else { continue }
                _ = try await dependencies.quickSets?.applyQuickSet(.add(categoryID: category.id, to: .card(cardID)), at: now)
            }
        }
        report.stage = "storing the suggestion history"
        if let suggestionKey = scenario.suggestionKey {
            _ = try await capture("9.00", scenario.merchant, card: nil, at: now.addingTimeInterval(-3 * hour), fileAs: suggestionKey)
        }
        report.stage = "storing the payment to file"
        let card = scenario.hasCard ? cardName : nil
        let amount = scenario.unreadableAmountText ?? (scenario.hasAmount ? amountText : nil)
        if scenario.hasDuplicate {
            // Within the detector's one-minute window, so the next capture is flagged.
            _ = try await capture(amount, scenario.merchant, card: card, at: now.addingTimeInterval(-10), fileAs: "food")
        }
        if scenario.hasSeveralPending {
            report.stage = "storing the other pending payments"
            for other in otherPending {
                _ = try await capture(other.amount, other.merchant, card: other.card, at: now.addingTimeInterval(-other.hoursAgo * hour), fileAs: nil)
            }
        }
        return try await capture(amount, scenario.merchant, card: card, at: now, fileAs: scenario.openedFileKey).id
    }
    #endif
}
