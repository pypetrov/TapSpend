import ExpenseCore
import SwiftUI

/// Settings > Categories: active custom and built-in categories, archived ones, and the add and
/// edit sheet. Rows show the stored name, symbol and color, so an edit appears at once.
struct CategoryListScreen: View {
    private enum Editor: Identifiable {
        case add
        case edit(CategorySnapshot)

        var id: UUID? {
            if case .edit(let category) = self { return category.id }
            return nil
        }
    }

    let store: any CategoryManaging
    @State private var model: CategoryListModel
    @State private var editor: Editor?

    init(store: any CategoryManaging) {
        self.store = store
        _model = State(initialValue: CategoryListModel(store: store))
    }

    var body: some View {
        content
            .navigationTitle("category.list.title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                Button("category.list.add", systemImage: "plus") { editor = .add }
                    .disabled(model.phase != .ready)
                    .accessibilityIdentifier("category.list.add")
            }
            .task { await model.observe() }
            .sheet(item: $editor) { editor in
                CategoryFormScreen(store: store, mode: mode(for: editor)) { self.editor = nil }
            }
            .alert(
                "category.issue.title",
                isPresented: Binding(get: { model.issue != nil }, set: { if !$0 { model.dismissIssue() } }),
                presenting: model.issue
            ) { _ in
                Button("category.issue.dismiss", role: .cancel) {}
            } message: { issue in
                Text(issue.message)
            }
    }

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .loading:
            ProgressView()
                .accessibilityIdentifier("category.list.loading")
        case .loadFailed:
            ContentUnavailableView {
                Label("category.list.loadFailed", systemImage: "exclamationmark.triangle")
            } actions: {
                Button("category.list.retry") { Task { await model.retry() } }
                    .accessibilityIdentifier("category.list.retry")
            }
        case .ready:
            list
        }
    }

    private var list: some View {
        List {
            section("category.section.custom", model.customActive)
            section("category.section.builtIn", model.builtInActive)
            section("category.section.archived", model.archived)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("category.list")
    }

    @ViewBuilder
    private func section(_ title: LocalizedStringKey, _ categories: [CategorySnapshot]) -> some View {
        if !categories.isEmpty {
            Section(title) {
                ForEach(categories) { category in
                    row(for: category)
                }
            }
        }
    }

    private func row(for category: CategorySnapshot) -> some View {
        Button { editor = .edit(category) } label: {
            HStack(spacing: 12) {
                CategoryIconView(symbolName: category.symbolName, colorToken: category.colorToken)
                Text(category.name)
                    .foregroundStyle(category.isArchived ? .secondary : .primary)
            }
        }
        // A button's label is tinted by default; names read as plain text, like the other lists.
        .foregroundStyle(.primary)
        .swipeActions(edge: .trailing) { archiveOrRestore(category) }
        .contextMenu { archiveOrRestore(category) }
        .accessibilityIdentifier("category.row.\(category.builtInKey ?? category.id.uuidString)")
    }

    @ViewBuilder
    private func archiveOrRestore(_ category: CategorySnapshot) -> some View {
        if category.isArchived {
            Button("category.action.restore", systemImage: "arrow.uturn.backward") {
                Task { await model.restore(category.id) }
            }
            .tint(.green)
            .accessibilityIdentifier("category.action.restore")
        } else {
            Button("category.action.archive", systemImage: "archivebox") {
                Task { await model.archive(category.id) }
            }
            .tint(.orange)
            .accessibilityIdentifier("category.action.archive")
        }
    }

    private func mode(for editor: Editor) -> CategoryFormModel.Mode {
        switch editor {
        case .add: .add
        case .edit(let category): .edit(category)
        }
    }
}
