import ExpenseCore
import SwiftUI

/// A formatted amount in an amount role. Large amounts stay on one line and shrink to half their size at most;
/// a changed value rolls its digits unless Reduce Motion is on (37.3, 37.14, 37.18).
struct AmountText: View {
    let text: String
    var role: TextRole = .rowAmount
    var level: TextLevel? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Text(verbatim: text)
            .textRole(role, level: level)
            .lineLimit(role == .rowAmount ? nil : 1)
            .minimumScaleFactor(role == .rowAmount ? 1 : 0.5)
            .contentTransition(reduceMotion ? .identity : .numericText())
            .animation(reduceMotion ? nil : .default, value: text)
    }
}

/// A Figure_Label above its Key_Figure, read by VoiceOver as one element, label first (37.4).
struct FigureView: View {
    let figure: FigureText
    var valueRole: TextRole = .keyFigure

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: figure.label)
                .textRole(.figureLabel)
            AmountText(text: figure.value, role: valueRole)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(figure.accessibilityLabel)
    }
}

/// A comparison as a badge: an arrow in the tone, the words, and a light capsule of the same tone (37.6, 37.15).
/// The words stay at the primary level: orange or green text on a light background is too faint to read
/// (about 2:1 against the 4.5:1 text needs), so the arrow and the capsule carry the tone.
struct ChangeBadge: View {
    let change: ChangeText

    var body: some View {
        Label {
            Text(verbatim: change.text)
        } icon: {
            Image(systemName: change.direction.symbolName)
                .foregroundStyle(change.direction.level.style)
        }
        .textRole(.changeBadge, level: .primary)
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        // A capsule on one line; when large text wraps the words, a capsule would bulge into an oval.
        .background(change.direction.level.style.opacity(0.15), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(change.text)
    }
}

extension ChangeDirection {
    /// The arrow that states the direction without color.
    var symbolName: String {
        switch self {
        case .more: "arrow.up.right"
        case .less: "arrow.down.right"
        case .same: "equal"
        }
    }

    /// Orange for more spending and green for less, as the owner chose (2026-12-29).
    var level: TextLevel {
        switch self {
        case .more: .warning
        case .less: .positive
        case .same: .secondary
        }
    }
}

/// A step number in a tinted circle, for the Automation_Guide and onboarding (37.12).
struct StepBadge: View {
    let number: Int
    @ScaledMetric(relativeTo: .subheadline) private var diameter: CGFloat = 28

    var body: some View {
        Text(verbatim: number.formatted())
            .textRole(.stepNumber)
            .frame(minWidth: diameter, minHeight: diameter)
            .background(.tint, in: Circle())
            .accessibilityHidden(true)
    }
}

/// A card's title on Home and Insights, larger and bolder than its rows (37.7).
struct SectionTitle: View {
    let key: LocalizedStringKey

    init(_ key: LocalizedStringKey) { self.key = key }

    var body: some View {
        Text(key)
            .textRole(.sectionTitle)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Key_Figures side by side in equal columns, stacked at accessibility text sizes (37.5, 37.14).
struct FigureGroup<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 16))
        layout { content }
    }
}

/// A value that needs attention, such as "Amount needs review" or "Possible duplicate": a warning SF Symbol and
/// words in the Status role, so it never looks like a captured value (37.9, 37.15). The symbol carries the warning
/// tone and the words stay primary, which orange text on a light background would not be readable as.
struct StatusLabel: View {
    let text: String
    var role: TextRole = .status
    var symbolName = "exclamationmark.triangle.fill"

    var body: some View {
        Label {
            Text(verbatim: text)
        } icon: {
            Image(systemName: symbolName)
                .foregroundStyle(TextLevel.warning.style)
        }
        .textRole(role, level: .primary)
    }
}
