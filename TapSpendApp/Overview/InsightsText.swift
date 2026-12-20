/// The localization keys of the Overview's insights, for the catalog-completeness test. All text lives
/// in `Localizable.xcstrings` (requirement 17.6). Keys with a value are written with their
/// placeholder, as the catalog stores them.
enum InsightsText {
    static let catalogKeys: [String] = [
        "insights.total.label", "insights.byCategory.title", "insights.byCard.title",
        "insights.category.uncategorized", "insights.category.unknown", "insights.card.unknown",
        "insights.count %lld", "insights.share.spoken %@",
        "insights.chart.title.day", "insights.chart.title.month", "insights.chart.peak %@ %@",
        "insights.chart.axis.date", "insights.chart.axis.amount",
        "insights.history.title", "overview.empty.title", "overview.empty.description", "overview.empty.add",
    ]
}
