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
        "insights.history.title", "insights.title", "insights.average.title", "insights.merchants.title",
        "insights.change.up %@", "insights.change.down %@", "insights.change.same", "insights.previous.label", "overview.empty.title", "overview.empty.description", "overview.empty.add",
        "chart.action.show", "chart.action.extend", "chart.action.clear",
        "activity.chart.currency", "activity.chart.clear", "activity.chart.hint",
        "activity.chart.selection.empty", "activity.chart.selection.noMatches",
        "insights.donut.axis.amount", "insights.donut.action.next",
        "insights.pace.title", "insights.pace.spent.label", "insights.pace.projection.label", "insights.pace.projectedUp %@", "insights.pace.projectedDown %@", "insights.pace.projectedSame", "insights.pace.samePointUp %@", "insights.pace.samePointDown %@", "insights.pace.samePointSame", "insights.pace.readout %@ %@ %@", "insights.pace.readout.previous %@ %@", "insights.pace.hint", "insights.pace.axis.day", "insights.pace.axis.amount", "insights.pace.series", "insights.pace.series.current", "insights.pace.series.previous", "insights.pace.series.projection", "insights.pace.action.next",
    ]
}
