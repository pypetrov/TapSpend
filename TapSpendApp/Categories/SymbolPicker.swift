import ExpenseCore
import SwiftUI

/// Chooses an SF Symbol from the curated palette, drawn in `colorToken`. Reusable wherever a
/// symbol is chosen.
struct SymbolPicker: View {
    @Binding var selection: String
    let colorToken: String

    var body: some View {
        SelectionGrid(
            options: CategoryPalette.symbolNames,
            selection: $selection,
            label: CategoryStyle.symbolLabel(for:),
            identifier: { "symbolPicker.\($0)" }
        ) { symbolName in
            Image(systemName: symbolName)
                .font(TextRole.sectionTitle.font)
                .imageScale(.large)
                .foregroundStyle(CategoryStyle.color(for: colorToken))
        }
        // A real container, so the option identifiers inside are kept.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("symbolPicker")
    }
}
