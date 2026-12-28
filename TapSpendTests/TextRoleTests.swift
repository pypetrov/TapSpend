import ExpenseCore
import SwiftUI
import Testing
@testable import TapSpend

/// Requirement 37: the Text_Roles and the shared text components.
@Suite("Text roles")
struct TextRoleTests {
    /// Default point sizes of the text styles (Apple's Dynamic Type table, Large), to compare prominence.
    private static let points: [Font.TextStyle: Int] = [
        .largeTitle: 34, .title: 28, .title2: 22, .title3: 20, .headline: 17, .body: 17, .callout: 16,
        .subheadline: 15, .footnote: 13, .caption: 12, .caption2: 11,
    ]
    private static let weights: [Font.Weight] = [.regular, .medium, .semibold, .bold]

    private func size(_ role: TextRole) -> Int { Self.points[role.textStyle]! }
    private func weightRank(_ role: TextRole) -> Int { Self.weights.firstIndex(of: role.weight)! }

    @Test func everyRoleIsATextStyleWithAReadableWeight() {
        for role in TextRole.allCases {
            #expect(Self.points[role.textStyle] != nil, "\(role)")
            // No light weights (Apple: avoid Ultralight, Thin and Light).
            #expect(Self.weights.contains(role.weight), "\(role)")
        }
    }

    @Test func moneyAndFiguresAreRoundedWithEqualWidthDigits() {
        for role in [TextRole.heroAmount, .keyFigure, .rowAmount, .changeBadge] {
            #expect(role.design == .rounded && role.monospacedDigits, "\(role)")
        }
        for role in [TextRole.rowTitle, .rowDetail, .body, .hint, .sectionTitle, .figureLabel] {
            #expect(role.design == .default && !role.monospacedDigits, "\(role)")
        }
        #expect(TextRole.chartLabel.monospacedDigits && TextRole.rowMeta.monospacedDigits)
    }

    /// Roles shown one above the other differ in size or weight, the first being the more prominent (37.2, 37.5).
    @Test func rolesShownTogetherDifferInSizeOrWeight() {
        let pairs: [(TextRole, TextRole)] = [
            (.heroAmount, .eyebrow), (.heroAmount, .keyFigure), (.keyFigure, .figureLabel), (.sectionTitle, .rowTitle),
            (.rowTitle, .rowDetail), (.rowAmount, .rowMeta), (.body, .hint), (.sectionTitle, .hint),
        ]
        for (prominent, quiet) in pairs {
            let larger = size(prominent) > size(quiet)
            let sameSizeHeavier = size(prominent) == size(quiet) && weightRank(prominent) > weightRank(quiet)
            #expect(larger || sameSizeHeavier, "\(prominent) over \(quiet)")
        }
        // The Hero_Amount is the largest text of a card.
        // The Hero_Amount is the largest text of a card; only an onboarding step's own title is as large.
        #expect(TextRole.allCases.allSatisfy { [.heroAmount, .screenTitle].contains($0) || size($0) < size(.heroAmount) })
    }

    @Test func levelsAndCaseFollowTheTable() {
        #expect(TextRole.figureLabel.level == .secondary && TextRole.rowDetail.level == .secondary)
        #expect(TextRole.hint.level == .secondary && TextRole.chartLabel.level == .secondary)
        #expect(TextRole.status.level == .warning && TextRole.link.level == .tint)
        #expect(TextRole.heroAmount.level == .primary && TextRole.rowTitle.level == .primary)
        #expect(TextRole.eyebrow.isUppercased && !TextRole.sectionTitle.isUppercased)
    }

    /// Orange and an up arrow for more spending, green and a down arrow for less (37.6, owner 2026-12-29).
    @Test func changeBadgesCarryAnArrowAndATone() {
        #expect(ChangeDirection.more.symbolName == "arrow.up.right" && ChangeDirection.more.level == .warning)
        #expect(ChangeDirection.less.symbolName == "arrow.down.right" && ChangeDirection.less.level == .positive)
        #expect(ChangeDirection.same.symbolName == "equal" && ChangeDirection.same.level == .secondary)
    }

    /// A difference that shows as €0.00 reads as the same, never "€0.00 more" (37.6).
    @Test func aComparisonUsesTheShownDifference() {
        func change(_ text: String) -> ChangeText {
            InsightsPresenter.change(Decimal(string: text)!, in: .eur, more: { "more \($0)" }, less: { "less \($0)" }, same: { "same" })
        }
        #expect(change("0.004") == ChangeText(direction: .same, text: "same"))
        #expect(change("12") == ChangeText(direction: .more, text: "more 12"))
        #expect(change("-5") == ChangeText(direction: .less, text: "less 5"))
    }

    @Test func aFigureIsReadLabelFirst() {
        #expect(FigureText(label: "Spent so far", value: "€80.00").accessibilityLabel == "Spent so far, €80.00")
    }
}
