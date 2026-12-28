import ExpenseCore
import SwiftUI
/// "More categories": a collapsed row that expands into every active category (requirement 10.10).
struct MoreCategoriesSection: View {
    let categories: [CategorySnapshot]
    /// The category the payment is filed under, if any.
    let chosenID: UUID?
    let onChoose: (UUID) -> Void
    @State private var isExpanded = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 22, style: .continuous) }
    var body: some View {
        VStack(spacing: 0) {
            Button(action: toggle) {
                HStack {
                    Text("picker.more").textRole(.rowTitle)
                    Spacer()
                    Image(systemName: "chevron.down")
                        .rotationEffect(.degrees(isExpanded ? 180 : 0))
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
                .padding(16)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(Text(isExpanded ? LocalizedStringKey("picker.more.expanded") : LocalizedStringKey("picker.more.collapsed")))
            .accessibilityIdentifier("picker.more")
            if isExpanded {
                ForEach(categories) { category in
                    Divider().padding(.leading, 16)
                    row(for: category)
                }
            }
        }
        .background(.regularMaterial, in: shape)
        .clipShape(shape)
    }
    private func toggle() {
        withAnimation(reduceMotion ? nil : .snappy) { isExpanded.toggle() }
    }
    private func row(for category: CategorySnapshot) -> some View {
        let isChosen = category.id == chosenID
        return Button { onChoose(category.id) } label: {
            HStack(spacing: 12) {
                CategoryIconView(symbolName: category.symbolName, colorToken: category.colorToken)
                Text(verbatim: category.name)
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if isChosen {
                    Image(systemName: "checkmark")
                        .foregroundStyle(Color.accentColor)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(category.name)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
        .accessibilityIdentifier("picker.more.\(PickerText.tileKey(for: category))")
    }
}
