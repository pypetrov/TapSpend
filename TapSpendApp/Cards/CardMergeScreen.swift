import ExpenseCore
import SwiftUI

/// Chooses the card to merge into and confirms with what moves (requirement 24.7). Shown inside the
/// card sheet; a merge closes the sheet because the source card no longer exists.
struct CardMergeScreen: View {
    @State private var model: CardMergeModel
    @State private var chosen: CardSnapshot?
    let onMerged: () -> Void

    init(store: any CardManaging, sourceID: UUID, onMerged: @escaping () -> Void) {
        _model = State(initialValue: CardMergeModel(store: store, sourceID: sourceID))
        self.onMerged = onMerged
    }

    var body: some View {
        content
            .navigationTitle("card.merge.title")
            .navigationBarTitleDisplayMode(.inline)
            .task { await model.load() }
            .confirmationDialog(
                "card.merge.confirm.title", isPresented: isConfirming, titleVisibility: .visible, presenting: chosen
            ) { target in
                Button("card.merge.confirm", role: .destructive) { merge(into: target) }
                    .accessibilityIdentifier("card.merge.confirm")
            } message: { target in
                Text(verbatim: model.confirmationMessage(for: target))
            }
    }

    private var isConfirming: Binding<Bool> {
        Binding(get: { chosen != nil }, set: { if !$0 { chosen = nil } })
    }

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .loading:
            ProgressView()
        case .loadFailed:
            ContentUnavailableView("card.list.loadFailed", systemImage: "exclamationmark.triangle")
        case .ready:
            list
        }
    }

    private var list: some View {
        List {
            if let issue = model.issue {
                Text(issue.message)
                    .foregroundStyle(.red)
                    .accessibilityIdentifier("card.merge.message")
            }
            Section {
                if model.targets.isEmpty {
                    Text("card.merge.empty")
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("card.merge.empty")
                }
                ForEach(model.targets) { target in
                    Button { chosen = target } label: {
                        HStack(spacing: 12) {
                            CategoryIconView(symbolName: CardStyle.symbolName, colorToken: target.colorToken)
                            Text(verbatim: target.displayName)
                        }
                    }
                    .foregroundStyle(.primary)
                    .accessibilityLabel(target.displayName)
                    .accessibilityIdentifier("card.merge.target.\(target.id.uuidString)")
                }
            } footer: {
                Text("card.merge.hint")
            }
        }
        .disabled(model.isMerging)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("card.merge")
    }

    private func merge(into target: CardSnapshot) {
        Task { if await model.merge(into: target) { onMerged() } }
    }
}
