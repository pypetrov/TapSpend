import ExpenseCore
import Foundation
import Testing
@testable import TapSpend
/// The picker's presentation rules that need no screen: the tile grid's shape for 1 to 7 tiles
/// (requirement 10.1), amount entry (10.15), which result shows which message, and the wording.
@Suite("Picker presentation")
struct PickerPresentationTests {
    // MARK: - Grid
    @Test(arguments: 1...7)
    func everyTileCountFormsABalancedBlock(count: Int) {
        let grid = PickerGridLayout(tileCount: count, isAccessibilitySize: false)
        let rows = grid.rowLengths
        #expect(rows.reduce(0, +) == count)
        #expect(rows.allSatisfy { (1...grid.columns).contains($0) })
        // Only the last row may be short, and by at most one tile so the block stays even.
        #expect(rows.dropLast().allSatisfy { $0 == grid.columns })
        #expect(grid.columns - (rows.last ?? 0) <= 1 || count == 1)
        // Never a lone tile under a longer row.
        #expect(count == 1 || rows.last != 1)
    }
    @Test func theColumnsForEachCountAreTheDesignedOnes() {
        let columns = (1...7).map { PickerGridLayout.columns(forTileCount: $0) }
        #expect(columns == [1, 2, 3, 2, 3, 3, 4])
        #expect(PickerGridLayout(tileCount: 7, isAccessibilitySize: false).rowLengths == [4, 3])
        #expect(PickerGridLayout(tileCount: 5, isAccessibilitySize: false).rowLengths == [3, 2])
    }
    @Test(arguments: 1...7)
    func accessibilityTextSizesUseOneColumnWithTheIconBesideTheName(count: Int) {
        let grid = PickerGridLayout(tileCount: count, isAccessibilitySize: true)
        #expect(grid.columns == 1)
        #expect(grid.rowLengths == Array(repeating: 1, count: count))
        #expect(!grid.stacksIconAboveName)
    }
    @Test func anEmptyGridHasNoRows() {
        #expect(PickerGridLayout(tileCount: 0, isAccessibilitySize: false).rowLengths.isEmpty)
    }
    // MARK: - Amount entry
    private func parse(_ text: String) -> Result<Money, AmountEntry.Issue> {
        AmountEntry.parse(text, defaultCurrency: .eur)
    }
    private func eur(_ text: String) -> Money { Money(amount: Decimal(string: text, locale: Locale(identifier: "en_US_POSIX"))!, currency: .eur) }
    @Test func typedTextParsesLikeACapturedAmount() {
        #expect(parse("12.50") == .success(eur("12.5")))
        #expect(parse(" 12,50 ") == .success(eur("12.5")))
        #expect(parse("1 234.5") == .success(eur("1234.5")))
        #expect(parse("$3") == .success(Money(amount: 3, currency: .usd)))
    }
    @Test func blankZeroAndNegativeTextIsRefusedWithItsOwnIssue() {
        #expect(parse("") == .failure(.empty))
        #expect(parse("  \n") == .failure(.empty))
        #expect(parse("0") == .failure(.notPositive))
        #expect(parse("-5") == .failure(.notPositive))
        #expect(parse("(5)") == .failure(.notPositive))
    }
    @Test func textThatIsNotAnAmountIsUnreadable() {
        #expect(parse("abc") == .failure(.unreadable))
        #expect(parse("12.5.5.5") == .failure(.unreadable))
        #expect(parse("€5 $5") == .failure(.unreadable))
    }
    // MARK: - Notices
    @Test func onlyOutcomesThatLeaveThePaymentUnchangedShowAMessage() {
        typealias Choose = CategoryPickerModel.ChooseResult
        #expect(PickerNotice(Choose.assigned) == nil)
        #expect(PickerNotice(Choose.expenseMissing) == nil)
        #expect(PickerNotice(Choose.ignored) == nil)
        #expect(PickerNotice(Choose.needsAmount) == .amountRequired)
        #expect(PickerNotice(Choose.categoryUnavailable) == .categoryUnavailable)
        #expect(PickerNotice(Choose.failed) == .saveFailed)
        typealias Edit = CategoryPickerModel.EditResult
        #expect(PickerNotice(Edit.saved) == nil)
        #expect(PickerNotice(Edit.invalidAmount(.empty)) == nil)
        #expect(PickerNotice(Edit.expenseMissing) == nil)
        #expect(PickerNotice(Edit.ignored) == nil)
        #expect(PickerNotice(Edit.failed) == .saveFailed)
    }
    // MARK: - Wording
    @Test func everyPickerKeyResolvesToRealText() {
        for key in PickerText.catalogKeys {
            let value = Bundle.main.localizedString(forKey: key, value: "MISSING", table: nil)
            #expect(value != "MISSING" && value != key, "\(key)")
        }
    }
    @Test func everyIssueAndNoticeHasAMessage() {
        let issues: [AmountEntry.Issue] = [.empty, .notPositive, .unreadable]
        let notices: [PickerNotice] = [.amountRequired, .categoryUnavailable, .saveFailed]
        let messages = issues.map(\.message) + notices.map(\.message)
        #expect(messages.allSatisfy { !$0.isEmpty && !$0.hasPrefix("picker.") })
        #expect(Set(messages).count == messages.count)
    }
    @Test func aSuggestedTileIsReadAsSuggestedAndOthersByName() {
        #expect(PickerText.tileLabel(name: "Groceries", isSuggested: true) == "Groceries, suggested")
        #expect(PickerText.tileLabel(name: "Groceries", isSuggested: false) == "Groceries")
    }
    @Test func tileKeysAreTheBuiltInKeyOrTheIdOfACustomCategory() throws {
        let groceries = try #require(CategoryCatalog.category(forKey: "groceries"))
        #expect(PickerText.tileKey(for: groceries) == "groceries")
        let custom = CategorySnapshot(id: UUID(), builtInKey: nil, name: "Pizza", symbolName: "fork.knife", colorToken: "red")
        #expect(PickerText.tileKey(for: custom) == custom.id.uuidString)
    }
}
