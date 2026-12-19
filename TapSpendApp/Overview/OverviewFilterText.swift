/// The localization keys of the Overview filters, for the catalog-completeness test. All text lives
/// in `Localizable.xcstrings` (requirement 17.6).
enum OverviewFilterText {
    static let catalogKeys: [String] = PeriodChoice.allCases.map(\.key) + [
        "overview.filter.period.label", "overview.filter.card.label", "overview.filter.category.label",
        "overview.filter.card.all", "overview.filter.category.all", "overview.filter.category.archived",
        "overview.custom.title", "overview.custom.start", "overview.custom.end",
        "overview.custom.apply", "overview.custom.cancel",
        "overview.period.issue.reversed", "overview.period.issue.unavailable",
    ]
}
