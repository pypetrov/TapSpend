import SwiftUI

/// How strongly a text stands out against its background, or which tone it carries (requirement 37.2).
enum TextLevel: Sendable, Equatable {
    case primary, secondary, tint
    /// Orange: more spending, and values that need attention.
    case warning
    /// Green: less spending.
    case positive
    /// White, on a tinted background such as a step number.
    case onTint
    /// Red: a validation message that blocks saving.
    case error
    var style: AnyShapeStyle {
        switch self {
        case .primary: AnyShapeStyle(.primary)
        case .secondary: AnyShapeStyle(.secondary)
        case .tint: AnyShapeStyle(.tint)
        case .warning: AnyShapeStyle(.orange)
        case .positive: AnyShapeStyle(.green)
        case .onTint: AnyShapeStyle(.white)
        case .error: AnyShapeStyle(.red)
        }
    }
}

/// Every Text_Role of the design's Text roles table (requirement 37). Each is a Dynamic Type text style with a weight,
/// a design and a level, so it follows the text size and Bold Text, and two roles shown together differ in size or
/// weight, not only in color.
enum TextRole: CaseIterable, Sendable {
    case sectionTitle, eyebrow, heroAmount, keyFigure, figureLabel, rowTitle, rowDetail, rowAmount, rowMeta
    case body, hint, status, changeBadge, link, chartLabel, stepNumber, controlLabel, screenTitle
    var textStyle: Font.TextStyle {
        switch self {
        case .heroAmount, .screenTitle: .largeTitle
        case .sectionTitle, .keyFigure: .title3
        case .rowTitle: .headline
        case .rowAmount, .body, .link: .body
        case .figureLabel, .rowDetail, .status, .changeBadge, .stepNumber, .controlLabel: .subheadline
        case .rowMeta, .hint: .footnote
        case .eyebrow, .chartLabel: .caption
        }
    }

    var weight: Font.Weight {
        switch self {
        case .sectionTitle, .heroAmount, .stepNumber, .screenTitle: .bold
        case .eyebrow, .keyFigure, .rowTitle, .rowAmount, .status, .changeBadge, .link, .controlLabel: .semibold
        case .figureLabel, .rowDetail, .rowMeta, .body, .hint, .chartLabel: .regular
        }
    }

    /// Money and figures are rounded, so numbers have their own look without a third typeface (37.3).
    var design: Font.Design {
        switch self {
        case .heroAmount, .keyFigure, .rowAmount, .changeBadge, .stepNumber: .rounded
        default: .default
        }
    }

    /// Digits of equal width, so amounts line up and do not jitter when they change.
    var monospacedDigits: Bool {
        switch self {
        case .heroAmount, .keyFigure, .rowAmount, .rowMeta, .changeBadge, .chartLabel: true
        default: false
        }
    }

    var level: TextLevel {
        switch self {
        case .sectionTitle, .heroAmount, .keyFigure, .rowTitle, .rowAmount, .body, .controlLabel, .screenTitle: .primary
        case .eyebrow, .figureLabel, .rowDetail, .rowMeta, .hint, .chartLabel, .changeBadge: .secondary
        case .status: .warning
        case .link: .tint
        case .stepNumber: .onTint
        }
    }

    /// Eyebrows sit above a Hero_Amount in small capitals.
    var isUppercased: Bool { self == .eyebrow }

    var font: Font {
        let font = Font.system(textStyle, design: design, weight: weight)
        return monospacedDigits ? font.monospacedDigit() : font
    }

    /// The role at a size the caller scales relative to the role's text style with `@ScaledMetric`, such as the
    /// picker's amount (37.17).
    func font(scaledSize size: CGFloat) -> Font {
        let font = Font.system(size: size, weight: weight, design: design)
        return monospacedDigits ? font.monospacedDigit() : font
    }
}

extension View {
    /// Styles the text with its role, at the role's level or at `level` when the context gives one, such as a
    /// Change_Badge's tone or a missing value shown at the secondary level.
    func textRole(_ role: TextRole, level: TextLevel? = nil) -> some View {
        font(role.font)
            .foregroundStyle((level ?? role.level).style)
            .textCase(role.isUppercased ? .uppercase : nil)
    }
}
