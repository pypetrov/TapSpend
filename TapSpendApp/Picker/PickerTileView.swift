import ExpenseCore
import SwiftUI
/// One quick-category button: a large symbol and the name on a native material. It is a single
/// VoiceOver element ("Groceries, suggested") with the identifier `picker.tile.<key>`.
struct PickerTileView: View {
    let tile: CategoryPickerContent.Tile
    /// True once the payment is filed under this category.
    let isChosen: Bool
    /// False in a single-column grid, where the symbol sits beside the name instead of above it.
    let stacksIconAboveName: Bool
    let action: () -> Void
    @ScaledMetric(relativeTo: .body) private var minHeight: CGFloat = 104
    @ScaledMetric(relativeTo: .body) private var padding: CGFloat = 12
    private var category: CategorySnapshot { tile.category }
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 22, style: .continuous) }
    var body: some View {
        Button(action: action) {
            content
                // Narrow tiles (four to a row) give the name the width the side padding would take.
                .padding(.horizontal, stacksIconAboveName ? padding / 2 : padding)
                .padding(.bottom, padding)
                // Keeps the Suggested badge, which straddles the top edge, clear of the symbol.
                .padding(.top, padding * 1.5)
                .frame(maxWidth: .infinity, minHeight: minHeight)
                .background(.regularMaterial, in: shape)
                .overlay { outline }
                .overlay(alignment: .top) { suggestedBadge }
                .overlay(alignment: .topTrailing) { chosenMark }
                .contentShape(shape)
        }
        .buttonStyle(PressScaleButtonStyle())
        .accessibilityLabel(PickerText.tileLabel(name: category.name, isSuggested: tile.isSuggested))
        .accessibilityAddTraits(isChosen ? .isSelected : [])
        .accessibilityIdentifier("picker.tile.\(PickerText.tileKey(for: category))")
    }
    private var content: some View {
        let layout = stacksIconAboveName
            ? AnyLayout(VStackLayout(spacing: 8))
            : AnyLayout(HStackLayout(spacing: 16))
        return layout {
            CategoryIconView(symbolName: category.symbolName, colorToken: category.colorToken, baseSize: 44)
            Text(verbatim: category.name)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)
                .multilineTextAlignment(stacksIconAboveName ? .center : .leading)
                // One line that shrinks, never a name broken mid-word ("Gro-ceries") in a narrow tile.
                .lineLimit(stacksIconAboveName ? 1 : nil)
                .minimumScaleFactor(stacksIconAboveName ? 0.5 : 0.75)
            if !stacksIconAboveName { Spacer(minLength: 0) }
        }
    }
    @ViewBuilder
    private var outline: some View {
        if isChosen {
            shape.strokeBorder(CategoryStyle.color(for: category.colorToken), lineWidth: 3)
        } else if tile.isSuggested {
            shape.strokeBorder(Color.accentColor.opacity(0.6), lineWidth: 2)
        } else {
            shape.strokeBorder(.separator, lineWidth: 0.5)
        }
    }
    /// Straddles the tile's top edge. The suggestion is only marked, never preselected (requirement 10.9).
    @ViewBuilder
    private var suggestedBadge: some View {
        if tile.isSuggested {
            Text("picker.suggested")
                .font(.caption2.weight(.bold))
                .foregroundStyle(.white)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Color.accentColor, in: .capsule)
                .alignmentGuide(.top) { $0[VerticalAlignment.center] }
        }
    }
    @ViewBuilder
    private var chosenMark: some View {
        if isChosen {
            Image(systemName: "checkmark.circle.fill")
                .font(.title3)
                .symbolRenderingMode(.palette)
                .foregroundStyle(.white, CategoryStyle.color(for: category.colorToken))
                .padding(8)
                .accessibilityHidden(true)
        }
    }
}
/// Shrinks slightly while pressed, so a tap on a large tile is visibly acknowledged.
private struct PressScaleButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .animation(reduceMotion ? nil : .snappy(duration: 0.15), value: configuration.isPressed)
    }
}
