import SwiftUI
/// What the Overview shows when no expense matches the filters (requirement 14.12): a short
/// explanation and an Add expense action.
struct InsightsEmptyView: View {
    let onAdd: @MainActor () -> Void
    var body: some View {
        // Wrapped in a plain stack: ContentUnavailableView drops a container identifier set on it directly
        // (CI run 50638787527 showed only the button's identifier).
        VStack {
            content
        }
        // A real container, so the button inside keeps its identifier.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("overview.empty")
    }
    private var content: some View {
        ContentUnavailableView {
            Label("overview.empty.title", systemImage: "tray")
        } description: {
            Text("overview.empty.description")
        } actions: {
            Button("overview.empty.add") { onAdd() }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("overview.empty.add")
        }
    }
}
