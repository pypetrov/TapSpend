import ExpenseCore
import SwiftUI

/// Settings > Quick categories: the default set and one row per card showing what the picker will
/// offer for it, either the card's own set or the default set it falls back to.
struct QuickSetOverviewScreen: View {
    let store: any QuickSetStoring
    @State private var model: QuickSetOverviewModel

    init(store: any QuickSetStoring) {
        self.store = store
        _model = State(initialValue: QuickSetOverviewModel(store: store))
    }

    var body: some View {
        content
            .navigationTitle("quickSet.overview.title")
            .navigationBarTitleDisplayMode(.inline)
            .task { await model.observe() }
    }

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .loading:
            ProgressView()
                .accessibilityIdentifier("quickSet.overview.loading")
        case .loadFailed:
            ContentUnavailableView {
                Label("quickSet.loadFailed", systemImage: "exclamationmark.triangle")
            } actions: {
                Button("quickSet.retry") { Task { await model.retry() } }
                    .accessibilityIdentifier("quickSet.overview.retry")
            }
        case .ready:
            list
        }
    }

    private var list: some View {
        List {
            if let defaultSet = model.defaultSet {
                Section {
                    link(for: defaultSet, title: String(localized: "quickSet.default.title"))
                        .accessibilityIdentifier("quickSet.overview.default")
                } footer: {
                    Text("quickSet.default.footer")
                }
            }
            Section("quickSet.cards.section") {
                if model.cards.isEmpty {
                    Text("quickSet.cards.empty")
                        .foregroundStyle(.secondary)
                }
                ForEach(model.cards) { summary in
                    link(for: summary, title: summary.card?.displayName ?? "")
                        .accessibilityIdentifier("quickSet.overview.card.\(summary.card?.id.uuidString ?? "")")
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("quickSet.overview")
    }

    private func link(for summary: QuickSetOverviewModel.Summary, title: String) -> some View {
        NavigationLink {
            QuickSetEditorScreen(title: title, store: store, target: summary.target)
        } label: {
            QuickSetSummaryRow(title: title, summary: summary)
        }
    }
}

/// A set's title, whether it is the card's own or the default, and its categories in order.
private struct QuickSetSummaryRow: View {
    let title: String
    let summary: QuickSetOverviewModel.Summary

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
            if summary.usesDefault {
                Text("quickSet.usesDefault")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            CategoryIconStrip(categories: summary.categories)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: label))
    }

    private var label: String {
        let names = summary.categories.map(\.name).formatted(.list(type: .and))
        guard summary.usesDefault else { return "\(title), \(names)" }
        return "\(title), \(String(localized: "quickSet.usesDefault")), \(names)"
    }
}

/// Category icons in a row that wraps onto more lines when large text makes them too wide.
private struct CategoryIconStrip: View {
    let categories: [CategorySnapshot]
    @ScaledMetric(relativeTo: .body) private var iconSize: CGFloat = 32
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: iconSize), spacing: 4, alignment: .leading)], spacing: 4) {
            ForEach(categories) { category in
                CategoryIconView(symbolName: category.symbolName, colorToken: category.colorToken)
            }
        }
    }
}
