import ExpenseCore
import Foundation

/// Debug-only test data for the Overview's insights: `-tapspend.uiTest.seed insights` stores a few
/// filed expenses in two currencies and two pending payments, all dated now, so they fall in "This
/// month". A Release build ignores the argument. Failures go to the picker fixture's report, which the
/// shell already shows on screen for the UI tests.
///
/// What it stores, for the UI test and the screenshots:
/// - EUR: Groceries 30.00 and 12.50 and Food 20.00 (cards "Revolut Visa" and "UBB Mastercard"),
///   Transport 10.00 with no card, and a pending 7.50. Total 80.00 in 5 expenses.
/// - The Transport expense is dated on a second day of the month (see `secondDay(after:)`), so the history has two day groups.
/// - USD: Entertainment 25.00 on "UBB Mastercard".
/// - A pending payment with no amount, which no total or breakdown counts.
enum InsightsFixture {
    static let argumentKey = "tapspend.uiTest.seed"
    static let scenarioName = "insights"

    #if DEBUG
    /// One filed expense: a built-in category key, the amount and its currency, and the card's name if any.
    struct FiledExpense {
        let categoryKey: String
        let amount: Decimal
        let currency: CurrencyCode
        let cardName: String?
        /// True for the expense dated on the month's second day instead of now.
        var onSecondDay = false
    }

    static let revolut = "Revolut Visa"
    static let ubb = "UBB Mastercard"

    static let filed = [
        FiledExpense(categoryKey: "groceries", amount: 30, currency: .eur, cardName: revolut),
        FiledExpense(categoryKey: "groceries", amount: 12.5, currency: .eur, cardName: revolut),
        FiledExpense(categoryKey: "food", amount: 20, currency: .eur, cardName: ubb),
        FiledExpense(categoryKey: "transport", amount: 10, currency: .eur, cardName: nil, onSecondDay: true),
        FiledExpense(categoryKey: "entertainment", amount: 25, currency: .usd, cardName: ubb),
    ]

    /// Another day that is still in the current month: yesterday, or tomorrow on the 1st, so "This month"
    /// holds both days whatever today is.
    static func secondDay(after now: Date, calendar: Calendar = .current) -> Date {
        let step = calendar.component(.day, from: now) > 1 ? -1 : 1
        return calendar.date(byAdding: .day, value: step, to: now) ?? now
    }
    /// The word after `-tapspend.uiTest.seed`, read from the raw arguments rather than through
    /// UserDefaults, which parses argument values as property lists.
    private static var requestedName: String? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-" + argumentKey), index + 1 < arguments.count else { return nil }
        return arguments[index + 1]
    }
    #endif

    /// Stores the scenario when it was requested. Does nothing without the launch argument or in a Release build.
    @MainActor
    static func seedIfRequested(in dependencies: AppDependencies, report: PickerFixture.Report) async {
        #if DEBUG
        guard let name = requestedName else { return }
        guard name == scenarioName else {
            report.fail("Unknown seed scenario \(name)")
            return
        }
        do {
            try await seed(in: dependencies, report: report)
        } catch {
            report.fail("\(report.stage): \(error)")
        }
        #endif
    }

    #if DEBUG
    /// Stores `filed` and the two pending payments. Internal so unit tests can run the data the UI tests open.
    @MainActor
    static func seed(in dependencies: AppDependencies, report: PickerFixture.Report) async throws {
        // The store itself, not `dependencies.repository`, which also posts notifications (see `PickerFixture.seed`).
        guard let controller = dependencies.controller else { throw PickerFixture.FixtureError.noStore }
        let repository = CoreDataRepository(controller: controller, preferences: dependencies.preferences)
        let now = Date()
        report.stage = "storing the cards"
        let cards = [
            try await repository.seedCard(walletName: revolut, colorToken: "purple", at: now),
            try await repository.seedCard(walletName: ubb, colorToken: "green", at: now),
        ]
        for expense in filed {
            report.stage = "storing a \(expense.categoryKey) expense"
            guard let category = CategoryCatalog.category(forKey: expense.categoryKey) else { continue }
            let card = cards.first { $0.displayName == expense.cardName }
            _ = try await repository.saveManual(
                ExpenseDraft(
                    money: Money(amount: expense.amount, currency: expense.currency), merchant: "Insights fixture",
                    cardID: card?.id, categoryID: category.id,
                    paymentDate: expense.onSecondDay ? secondDay(after: now) : now),
                at: now)
        }
        report.stage = "storing the pending payments"
        for input in [
            CapturedPaymentInput(amount: "€7.50", merchant: "Insights pending", cardName: revolut),
            CapturedPaymentInput(amount: nil, merchant: "Insights no amount", cardName: revolut),
        ] {
            _ = try await repository.capture(input, at: now, defaultCurrency: dependencies.preferences.defaultCurrency)
        }
    }
    #endif
}
