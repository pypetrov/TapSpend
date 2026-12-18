import SwiftUI

/// A grid of single-choice options, shared by the symbol and color pickers.
struct SelectionGrid<Option: Hashable, Content: View>: View {
    let options: [Option]
    @Binding var selection: Option
    let label: (Option) -> String
    let identifier: (Option) -> String
    @ViewBuilder let content: (Option) -> Content

    /// Grows with the text size so large symbols get their own cell instead of overlapping.
    @ScaledMetric(relativeTo: .title2) private var cellSize: CGFloat = 48

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: cellSize), spacing: 8)], spacing: 8) {
            ForEach(options, id: \.self) { option in
                let isSelected = option == selection
                Button { selection = option } label: {
                    content(option)
                        .frame(minWidth: cellSize, minHeight: cellSize)
                        .overlay {
                            if isSelected {
                                Circle().strokeBorder(Color.accentColor, lineWidth: 3)
                            }
                        }
                        .contentShape(.circle)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(label(option))
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .accessibilityIdentifier(identifier(option))
            }
        }
    }
}
