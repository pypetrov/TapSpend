#if DEBUG
import ExpenseCore
import Foundation

/// The files behind the Debug "Restore test file" row (`-tapspend.uiTest.backupFixture`). `valid` is a small
/// backup made in code: the built-in categories, one card and three payments, one of them pending.
enum BackupFixture {
    static func data(_ name: String) -> Data? {
        switch name {
        case "valid": try? BackupCodec().encode(valid)
        case "invalid": Data("This is not a backup".utf8)
        case "newer": Data(#"{"formatVersion": 99}"#.utf8)
        default: nil
        }
    }

    private static var valid: BackupDocument {
        let card = CardSnapshot(walletName: "Fixture Visa", displayName: "Fixture Visa", colorToken: "purple")
        let groceries = CategoryCatalog.category(forKey: "groceries")!.id
        // Paid in the last minutes, so the payments fall in Activity's default "This month".
        let day = Date().addingTimeInterval(-180)
        func paid(_ amount: String, _ merchant: String, _ category: UUID?, offset: Double) -> ExpenseSnapshot {
            ExpenseSnapshot(money: Money(amount: Decimal(string: amount)!, currency: .eur), merchant: merchant,
                            paymentDate: day.addingTimeInterval(offset), categorizedAt: category.map { _ in day },
                            source: .automated, cardID: card.id, categoryID: category)
        }
        return BackupDocument(
            createdAt: day, appVersion: "fixture", categories: CategoryCatalog.builtIn, cards: [card],
            quickSets: QuickSetState(defaultCategoryIDs: CategoryCatalog.suggestedDefaultCategoryIDs),
            expenses: [paid("4.20", "Restored Bakery", groceries, offset: 0), paid("15.00", "Restored Market", groceries, offset: 60),
                       paid("7.50", "Restored Pending", nil, offset: 120)])
    }
}
#endif
