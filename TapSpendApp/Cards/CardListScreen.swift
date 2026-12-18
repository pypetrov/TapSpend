import ExpenseCore
import SwiftUI

/// Settings > Cards: every registered card with its color, and the add and edit sheet. Rows show
/// the stored display name and color, so an edit appears at once.
struct CardListScreen: View {
    private enum Editor: Identifiable {
        case add
        case edit(CardSnapshot)

        var id: UUID? {
            if case .edit(let card) = self { return card.id }
            return nil
        }
    }

    let store: any CardManaging
    let quickSets: (any QuickSetStoring)?
    @State private var model: CardListModel
    @State private var editor: Editor?

    init(store: any CardManaging, quickSets: (any QuickSetStoring)?) {
        self.store = store
        self.quickSets = quickSets
        _model = State(initialValue: CardListModel(store: store))
    }

    var body: some View {
        content
            .navigationTitle("card.list.title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                Button("card.list.add", systemImage: "plus") { editor = .add }
                    .disabled(model.phase != .ready)
                    .accessibilityIdentifier("card.list.add")
            }
            .task { await model.observe() }
            .sheet(item: $editor) { editor in
                CardFormScreen(store: store, quickSets: quickSets, mode: mode(for: editor)) { self.editor = nil }
            }
    }

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .loading:
            ProgressView()
                .accessibilityIdentifier("card.list.loading")
        case .loadFailed:
            ContentUnavailableView {
                Label("card.list.loadFailed", systemImage: "exclamationmark.triangle")
            } actions: {
                Button("card.list.retry") { Task { await model.retry() } }
                    .accessibilityIdentifier("card.list.retry")
            }
        case .ready:
            list
        }
    }

    private var list: some View {
        List {
            if model.cards.isEmpty {
                Text("card.list.empty")
                    .foregroundStyle(.secondary)
            }
            ForEach(model.cards) { card in
                row(for: card)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("card.list")
    }

    private func row(for card: CardSnapshot) -> some View {
        Button { editor = .edit(card) } label: {
            HStack(spacing: 12) {
                CategoryIconView(symbolName: CardStyle.symbolName, colorToken: card.colorToken)
                VStack(alignment: .leading) {
                    Text(card.displayName)
                    if card.displayName != card.walletName {
                        Text(card.walletName)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .foregroundStyle(.primary)
        .accessibilityLabel(card.displayName)
        .accessibilityValue(card.displayName == card.walletName ? "" : card.walletName)
        .accessibilityIdentifier("card.row.\(card.id.uuidString)")
    }

    private func mode(for editor: Editor) -> CardFormModel.Mode {
        switch editor {
        case .add: .add
        case .edit(let card): .edit(card)
        }
    }
}
