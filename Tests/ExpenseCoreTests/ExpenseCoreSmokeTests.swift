import Testing
@testable import ExpenseCore

@Suite("ExpenseCore smoke")
struct ExpenseCoreSmokeTests {
    @Test func moduleIsReachable() {
        #expect(ExpenseCoreInfo.moduleName == "ExpenseCore")
    }
}
