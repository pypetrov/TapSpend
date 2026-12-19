import SwiftUI

/// The Overview's insights: one section per currency, each with its total and its category and card
/// breakdowns (requirement 14). The model decides everything; this view only lays it out.
struct InsightsView: View {
    let model: InsightsModel

    var body: some View {
        VStack(spacing: 16) {
            ForEach(model.sections) { section in
                InsightsSectionView(section: section)
            }
            // Task 9.3 replaces this text with the empty state (requirement 14.12) and adds the charts
            // and the grouped expense list below the sections, reading `model.snapshot`.
            if model.isEmpty {
                Text("insights.empty")
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("insights.empty")
            }
        }
        .frame(maxWidth: .infinity)
        // A real container, so the sections' identifiers inside are kept.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("insights")
    }
}
