import Foundation

/// The built-in category library (requirement 2.1).
///
/// Identifiers are fixed forever: stored expenses and quick sets refer to them, so they must
/// never be renumbered. Add new categories at the end with new identifiers.
public enum CategoryCatalog {
    private static func entry(_ id: String, _ key: String, _ name: String, _ symbol: String, _ color: String) -> CategorySnapshot {
        CategorySnapshot(id: UUID(uuidString: id)!, builtInKey: key, name: name, symbolName: symbol, colorToken: color)
    }

    public static let builtIn: [CategorySnapshot] = [
        entry("9A97E278-F316-54AE-924D-AB42C03C9CD9", "groceries", "Groceries", "cart", "green"),
        entry("D8213C0A-F8FA-5A06-9422-8B0ADFDC0626", "food", "Food", "fork.knife", "orange"),
        entry("EC43693B-330B-53C9-9895-AC2B947B49A0", "coffee", "Coffee", "cup.and.saucer", "brown"),
        entry("A94734E0-49FA-55B7-9695-3207497EDD08", "drinks", "Drinks", "wineglass", "purple"),
        entry("F1EAC3B9-703E-5D13-8299-696E7836B074", "cigarettes", "Cigarettes", "flame", "gray"),
        entry("F8BB1B13-42F0-5983-AE7E-BD6739327EE4", "transport", "Transport", "bus", "blue"),
        entry("504C08C1-ECB6-500E-A6AE-BD64B231B4A2", "fuel", "Fuel", "fuelpump", "red"),
        entry("63BD1BAB-C71C-59DC-A0FA-39397748594A", "shopping", "Shopping", "bag", "pink"),
        entry("EAC66CCE-2A4B-5F92-BDD0-41B534F29D91", "tech", "Tech", "laptopcomputer", "indigo"),
        entry("3C687951-E9A1-57A7-9A45-02CE56B2F359", "sport", "Sport", "figure.run", "mint"),
        entry("99F6F3BE-E8E3-533B-9103-64BFBC112D14", "health", "Health", "cross.case", "red"),
        entry("F1FF1102-9EF6-5D21-A495-88C4A8B239B6", "beauty", "Beauty", "sparkles", "pink"),
        entry("31AAC4EE-2E30-5B52-8867-0BB0714A0EB3", "home", "Home", "house", "teal"),
        entry("2C1A65DB-01FE-5DCB-BCE6-CB5EC5784700", "bills", "Bills", "doc.text", "gray"),
        entry("37F2A2C4-93CB-54C7-85F1-D2856A13657B", "subscriptions", "Subscriptions", "arrow.triangle.2.circlepath", "indigo"),
        entry("DF619A9E-279F-5AF5-A7CD-822AFB72AE8F", "entertainment", "Entertainment", "film", "purple"),
        entry("A452D330-524A-5686-8F94-5975921B1DD1", "travel", "Travel", "airplane", "cyan"),
        entry("A9B007FA-798F-5360-9808-56F7546AD3A2", "gifts", "Gifts", "gift", "pink"),
        entry("D65F0999-C8E2-54CD-A547-EB617B6F9A6C", "pets", "Pets", "pawprint", "brown"),
        entry("12EC08B9-5603-5C9F-9ED7-BA0A7D395201", "kids", "Kids", "teddybear", "yellow"),
        entry("E8998A07-8F1F-5B41-8E93-63B3B3BEC8BF", "education", "Education", "book", "blue"),
        entry("358C571A-B386-5C99-82C5-50E943695914", "other", "Other", "ellipsis.circle", "gray"),
    ]

    /// Pre-selected in onboarding as the suggested Default_Quick_Set (requirement 1.3).
    public static let suggestedDefaultKeys: [String] = ["groceries", "food", "drinks", "cigarettes", "transport"]

    public static func category(forKey key: String) -> CategorySnapshot? {
        builtIn.first { $0.builtInKey == key }
    }

    public static var suggestedDefaultCategoryIDs: [UUID] {
        suggestedDefaultKeys.compactMap { category(forKey: $0)?.id }
    }
}
