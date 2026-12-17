import SwiftUI

/// A grid of single-choice options, shared by the symbol and color pickers.
struct SelectionGrid<Option: Hashable, Content: View>: View {
    let options: [Option]
    @Binding var selection: Option
    let label: (Option) -> String
    let identifier: (Option) -> String
    @ViewBuilder let content: (Option) -> Content

    private let columns = [GridItem(.adaptive(minimum: 48), spacing: 8)]

    var body: some View {
        LazyVGrid(columns: columns, spacing: 8) {
            ForEach(options, id: \.self) { option in
                let isSelected = option == selection
                Button { selection = option } label: {
                    content(option)
                        .frame(minWidth: 44, minHeight: 44)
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
