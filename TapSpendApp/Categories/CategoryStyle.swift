import SwiftUI

/// How category symbols and color tokens are drawn and spoken. The token lists themselves are
/// `CategoryPalette` in `ExpenseCore`. Cards use the same colors.
enum CategoryStyle {
    static func color(for token: String) -> Color {
        switch token {
        case "red": .red
        case "orange": .orange
        case "yellow": .yellow
        case "green": .green
        case "mint": .mint
        case "teal": .teal
        case "cyan": .cyan
        case "blue": .blue
        case "indigo": .indigo
        case "purple": .purple
        case "pink": .pink
        case "brown": .brown
        default: .gray
        }
    }

    /// The localized name VoiceOver reads for a color token.
    static func colorName(for token: String) -> String {
        Bundle.main.localizedString(forKey: "category.color.\(token)", value: nil, table: nil)
    }

    /// The localized name VoiceOver reads for a symbol.
    static func symbolLabel(for symbolName: String) -> String {
        Bundle.main.localizedString(forKey: "category.symbol.\(symbolName)", value: nil, table: nil)
    }
}
