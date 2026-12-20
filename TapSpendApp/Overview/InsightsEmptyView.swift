import SwiftUI
/// What the Overview shows when no expense matches the filters (requirement 14.12): a short
/// explanation and an Add expense action.
struct InsightsEmptyView: View {
    let onAdd: @MainActor () -> Void
    var body: some View {
        ContentUnavailableView {
            Label("overview.empty.title", systemImage: "tray")
        } description: {
            Text("overview.empty.description")
        } actions: {
            Button("overview.empty.add") { onAdd() }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("overview.empty.add")
        }
        // A real container, so the button inside keeps its identifier.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("overview.empty")
    }
}
