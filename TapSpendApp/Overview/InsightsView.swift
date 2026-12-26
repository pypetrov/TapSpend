import SwiftUI
/// The Overview's insights (requirement 14): one section per currency with its total, chart and
/// breakdowns, then the expenses grouped by day, or the empty state when nothing matches the filters.
/// The model decides everything; this view only lays it out. `onOpen` shows a route over the Overview.
struct InsightsView: View {
    let model: InsightsModel
    /// False on the Insights tab, which has no payment list: that is the Activity tab's job.
    var showsHistory = true
    let onOpen: @MainActor (AppRoute) -> Void
    var body: some View {
        if model.isEmpty {
            // Not inside the `insights` container: a container whose only child is another one of the same
            // size is merged with it, and the inner identifier is lost (CI run 50642379557).
            InsightsEmptyView { onOpen(.addExpense) }
        } else {
            VStack(spacing: 16) {
                ForEach(model.sections) { section in
                    InsightsSectionView(section: section) { onOpen(.activity($0)) }
                }
                if showsHistory { InsightsHistoryView(days: model.days, onSelect: onOpen) }
            }
            .frame(maxWidth: .infinity)
            // A real container, so the sections' identifiers inside are kept.
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("insights")
        }
    }
}
