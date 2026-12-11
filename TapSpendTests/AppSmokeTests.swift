import Testing
import ExpenseCore
@testable import TapSpend

@Suite("App smoke")
struct AppSmokeTests {
    @Test func expenseCoreIsLinked() {
        #expect(ExpenseCoreInfo.moduleName == "ExpenseCore")
    }
}
