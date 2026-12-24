import SwiftUI

/// The Insights tab: the filter row over the totals, charts and breakdowns of the filtered period, with the
/// average per day, the change from the preceding period and the top merchants (requirements 27.13 to 27.16).
/// It is a short `ScrollView`; the payment list lives on the Activity tab.
struct InsightsScreen: View {
    let session: AppSession
    let filter: OverviewFilterModel
    @State private var model: InsightsModel

    init(session: AppSession, dependencies: AppDependencies, filter: OverviewFilterModel) {
        self.session = session
        self.filter = filter
        _model = State(initialValue: InsightsModel(store: LiveInsightsStore(dependencies: dependencies), calendar: filter.calendar))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    FilterRow(model: filter)
                    InsightsView(model: model, showsHistory: false) { route in
                        Task { await session.router.open(route) }
                    }
                }
                .padding()
            }
            .scrollBounceBehavior(.basedOnSize)
            .navigationTitle("insights.title")
            // The totals follow the filters and the store: a new query restarts the load and its observation.
            .task(id: filter.query) { await model.observe(query: filter.query, preceding: filter.precedingInterval) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("insights.tab")
    }
}
