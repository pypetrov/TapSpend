/// The localization keys of the Overview's insights, for the catalog-completeness test. All text lives
/// in `Localizable.xcstrings` (requirement 17.6). Keys with a value are written with their
/// placeholder, as the catalog stores them.
enum InsightsText {
    static let catalogKeys: [String] = [
        "insights.total.label", "insights.byCategory.title", "insights.byCard.title",
        "insights.category.uncategorized", "insights.category.unknown", "insights.card.unknown",
        "insights.empty", "insights.count %lld", "insights.share.spoken %@",
    ]
}
