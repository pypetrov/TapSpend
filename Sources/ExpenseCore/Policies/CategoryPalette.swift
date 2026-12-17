import Foundation

/// The symbols and colors a category (or, for colors, a card) can be given.
///
/// Both lists are closed and curated, so a stored token is always one the app can draw and name.
/// Every built-in category uses a value from these lists.
public enum CategoryPalette {
    /// Symbol used for a new custom category until the user picks another.
    public static let defaultSymbolName = "tag"
    /// Color used for a new custom category until the user picks another.
    public static let defaultColorToken = "blue"

    /// SF Symbol names, in the order they are offered.
    public static let symbolNames: [String] = [
        "tag", "cart", "basket", "fork.knife", "cup.and.saucer", "wineglass", "flame",
        "bus", "car", "bicycle", "airplane", "fuelpump", "bag", "tshirt", "laptopcomputer",
        "phone", "camera", "gamecontroller", "film", "music.note", "figure.run", "cross.case",
        "pills", "sparkles", "scissors", "house", "wrench.and.screwdriver", "doc.text",
        "arrow.triangle.2.circlepath", "creditcard", "banknote", "briefcase", "gift",
        "pawprint", "teddybear", "book", "graduationcap", "leaf", "heart", "star",
        "ellipsis.circle",
    ]

    /// Color tokens, in the order they are offered.
    public static let colorTokens: [String] = [
        "red", "orange", "yellow", "green", "mint", "teal", "cyan",
        "blue", "indigo", "purple", "pink", "brown", "gray",
    ]

    public static func isKnown(symbolName: String) -> Bool { symbolNames.contains(symbolName) }
    public static func isKnown(colorToken: String) -> Bool { colorTokens.contains(colorToken) }
}
