import ExpenseCore
import SwiftUI

/// Settings > Cards: every card a payment created, with its color, Wallet names and payment count.
/// A row opens the card's sheet, where its name and color are edited and it is merged into another card.
struct CardListScreen: View {
    let store: any CardManaging
    let quickSets: (any QuickSetStoring)?
    /// Runs the card deletion; nil hides "Delete card" (tests that build the page without the app's wiring).
    let coordinator: DestructiveActionCoordinator?
    let onChange: @MainActor () -> Void
    @State private var model: CardListModel
    @State private var editing: CardSnapshot?

    init(
        store: any CardManaging, quickSets: (any QuickSetStoring)?,
        coordinator: DestructiveActionCoordinator? = nil, onChange: @escaping @MainActor () -> Void = {}
    ) {
        self.store = store
        self.quickSets = quickSets
        self.coordinator = coordinator
        self.onChange = onChange
        _model = State(initialValue: CardListModel(store: store))
    }

    var body: some View {
        content
            .navigationTitle("card.list.title")
            .navigationBarTitleDisplayMode(.inline)
            .task { await model.observe() }
            .sheet(item: $editing) { card in
                CardFormScreen(store: store, quickSets: quickSets, card: card, coordinator: coordinator, onChange: onChange) { editing = nil }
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
            Section {
                if model.cards.isEmpty {
                    Text("card.list.empty")
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("card.list.empty")
                }
                ForEach(model.cards) { card in
                    row(for: card)
                }
            } footer: {
                Text("card.list.note")
                    .accessibilityIdentifier("card.list.note")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("card.list")
    }

    private func row(for card: CardSnapshot) -> some View {
        let names = card.aliases.map(\.walletName)
        let count = model.paymentCount(of: card)
        return Button { editing = card } label: {
            HStack(spacing: 12) {
                CategoryIconView(symbolName: CardStyle.symbolName, colorToken: card.colorToken)
                VStack(alignment: .leading) {
                    Text(verbatim: card.displayName)
                    Text(verbatim: CardText.walletNamesLine(names))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Text(verbatim: CardText.payments(count))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .foregroundStyle(.primary)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(card.displayName)
        .accessibilityValue(CardText.rowDetail(walletNames: names, paymentCount: count))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("card.row.\(card.id.uuidString)")
    }
}
