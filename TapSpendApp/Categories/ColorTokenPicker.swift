import ExpenseCore
import SwiftUI

/// Chooses a color from the curated palette. Reusable wherever a color is chosen, such as cards.
struct ColorTokenPicker: View {
    @Binding var selection: String

    var body: some View {
        SelectionGrid(
            options: CategoryPalette.colorTokens,
            selection: $selection,
            label: CategoryStyle.colorName(for:),
            identifier: { "colorPicker.\($0)" }
        ) { token in
            Circle()
                .fill(CategoryStyle.color(for: token))
                .padding(6)
        }
        // A real container, so the option identifiers inside are kept.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("colorPicker")
    }
}
