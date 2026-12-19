import SwiftUI
/// The Pending Inbox (requirements 11.2 and 11.3): every payment still waiting for a category,
/// oldest first, following the store live. Selecting a payment hands its route to `onSelect`, which
/// opens its picker over this screen, so closing the picker returns here.
struct PendingInboxScreen: View {
    let model: PendingOverviewModel
    let onSelect: @MainActor (AppRoute) -> Void
    var body: some View {
        content
            .navigationTitle("pending.inbox.title")
            .navigationBarTitleDisplayMode(.inline)
            // Home's observer stops while this screen covers it, so the Inbox follows the store itself.
            .task { await model.observe() }
    }
    @ViewBuilder
    private var content: some View {
        if model.rows.isEmpty {
            ContentUnavailableView {
                Label("pending.inbox.empty.title", systemImage: "tray")
            } description: {
                Text("pending.inbox.empty.description")
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("pending.empty")
        } else {
            List(model.rows) { row in
                Button { onSelect(row.route) } label: { PendingRowView(row: row) }
                    // A button's label is tinted by default; the row reads as plain text, like the other lists.
                    .foregroundStyle(.primary)
                    .accessibilityIdentifier("pending.row.\(row.id.uuidString)")
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("pending.list")
        }
    }
}
