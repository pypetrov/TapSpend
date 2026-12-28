import ExpenseCore
import SwiftUI
#if DEBUG
/// Debug-only: lists what the store holds, so a UI test can check that the manual expense form really
/// stored or changed an expense (there is no history screen yet). Drawn only when the app is launched
/// with `-tapspend.uiTest.expenseDiagnostics YES`, and a Release build has no such view.
struct StoredExpenseDiagnostics: View {
    static let argumentKey = "tapspend.uiTest.expenseDiagnostics"
    static var isRequested: Bool { UserDefaults.standard.bool(forKey: argumentKey) }
    /// One line for the whole store: how many expenses, then amount, currency, source and whether
    /// each is filed, newest change first.
    static func summary(of expenses: [ExpenseSnapshot]) -> String {
        let details = expenses.sorted { $0.modifiedAt > $1.modifiedAt }.map { expense in
            let amount = expense.money.map { "\(DecimalCodec.encode($0.amount)) \($0.currency.rawValue)" } ?? "no amount"
            return "\(amount) \(expense.source.rawValue) \(expense.isPending ? "pending" : "filed") \(expense.merchant ?? "-")"
        }
        return (["expenses=\(expenses.count)"] + details).joined(separator: "; ")
    }
    let session: AppSession
    let repository: any ExpenseRepository
    @State private var text = ""
    var body: some View {
        Text(verbatim: text)
            .textRole(.hint, level: .primary)
            .padding(6)
            .background(.yellow.opacity(0.85), in: .rect(cornerRadius: 6))
            .padding(4)
            .accessibilityIdentifier("diagnostics.expenses")
            .allowsHitTesting(false)
            .task(id: session.refreshToken) {
                let expenses = (try? await repository.query(ExpenseQuery())) ?? []
                text = Self.summary(of: expenses)
            }
    }
}
#endif
