import ExpenseCore
import SwiftUI

/// The Activity tab: the filter row over a native, sectioned list of payments (requirements 27.8 to
/// 27.12 and 29). A `List` builds one lazy cell per payment and puts no material behind a day, so a new
/// day section does not change what is on screen and the list keeps the visible rows in place.
struct ActivityScreen: View {
    let session: AppSession
    let dependencies: AppDependencies
    let filter: OverviewFilterModel
    @State private var model: ActivityModel
    @State private var pending: PendingOverviewModel
    @State private var isInboxPresented = false
    @State private var deleting: HistoryRow?
    @State private var changing: HistoryRow?

    init(session: AppSession, dependencies: AppDependencies, filter: OverviewFilterModel) {
        self.session = session
        self.dependencies = dependencies
        self.filter = filter
        _model = State(initialValue: ActivityModel(
            store: LiveActivityStore(dependencies: dependencies), calendar: filter.calendar,
            defaultCurrency: dependencies.preferences.defaultCurrency))
        _pending = State(initialValue: PendingOverviewModel(store: LivePendingStore(dependencies: dependencies)))
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                FilterRow(model: filter)
                    .padding(.horizontal)
                    .padding(.vertical, 8)
                content
            }
            .navigationTitle("activity.title")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("activity.add", systemImage: "plus") { Task { await session.router.open(.addExpense) } }
                        .accessibilityIdentifier("activity.add")
                }
            }
            // Always shown under the title, so the search is visible without pulling the list down.
            .searchable(text: searchBinding, placement: .navigationBarDrawer(displayMode: .always), prompt: Text("activity.search.prompt"))
            .navigationDestination(isPresented: $isInboxPresented) {
                PendingInboxScreen(model: pending) { route in Task { await session.router.open(route) } }
            }
            .task { await pending.observe() }
            .task(id: filter.query) { await model.observe(query: filter.query) }
            .sheet(item: $changing) { row in
                CategoryChoiceSheet(categories: model.activeCategories) { category in
                    Task {
                        if await model.changeCategory(of: row.id, to: category.id) {
                            session.dataDidChange()
                            changing = nil
                        }
                    }
                }
            }
            .confirmationDialog(
                Text(verbatim: DataText.deleteTitle(1)), isPresented: isConfirmingDelete, titleVisibility: .visible, presenting: deleting
            ) { row in
                Button("data.delete.confirm", role: .destructive) {
                    Task { if await model.delete(row.id) { session.dataDidChange() } }
                }
                .accessibilityIdentifier("activity.delete.confirm")
                Button("data.delete.cancel", role: .cancel) {}
            }
            .alert("data.result.failed", isPresented: failureBinding) {
                Button("activity.ok") { model.dismissFailure() }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("activity")
    }

    // MARK: - Content

    @ViewBuilder
    private var content: some View {
        if !model.hasLoaded {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if model.periodCount == 0 {
            ContentUnavailableView {
                Label("activity.empty.title", systemImage: "tray")
            } description: {
                Text("activity.empty.description")
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("activity.empty")
            .overlay(alignment: .top) { pendingLink }
        } else if model.days.isEmpty && model.chartSelection == nil {
            ContentUnavailableView.search(text: model.searchText)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("activity.noMatches")
        } else {
            list
        }
    }

    private var list: some View {
        List {
            if pending.count > 0 {
                Section { pendingLink.listRowInsets(.init()).listRowBackground(Color.clear) }
            }
            if model.chart != nil {
                Section { ActivityChartRow(model: model) }
            }
            if model.days.isEmpty {
                // Only with a selection: the chart and its chip must stay, so the selection can be cleared.
                Section {
                    Text(model.isSearching ? LocalizedStringKey("activity.chart.selection.noMatches") : LocalizedStringKey("activity.chart.selection.empty"))
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("activity.chart.selection.empty")
                }
            }
            ForEach(model.days) { day in
                Section {
                    ForEach(day.rows) { row in
                        Button { Task { await session.router.open(row.route) } } label: { HistoryRowView(row: row) }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier(row.identifier)
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                Button(role: .destructive) { deleting = row } label: {
                                    Label("activity.action.delete", systemImage: "trash")
                                }
                                .accessibilityIdentifier("activity.swipe.delete")
                                Button { changing = row } label: {
                                    Label("activity.action.changeCategory", systemImage: "tag")
                                }
                                .tint(.blue)
                                .accessibilityIdentifier("activity.swipe.changeCategory")
                            }
                    }
                } header: {
                    Text(verbatim: day.title)
                        .accessibilityIdentifier(day.identifier)
                }
            }
        }
        .listStyle(.insetGrouped)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("activity.list")
    }

    /// The link to the Pending Inbox, shown while a payment waits for a category (requirement 27.12).
    @ViewBuilder
    private var pendingLink: some View {
        if pending.count > 0 {
            PendingBannerView(count: pending.count, identifier: "activity.pending") { isInboxPresented = true }
                .padding(.horizontal)
        }
    }

    // MARK: - Bindings

    private var searchBinding: Binding<String> {
        Binding(get: { model.searchText }, set: { model.updateSearch($0) })
    }

    private var isConfirmingDelete: Binding<Bool> {
        Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } })
    }

    private var failureBinding: Binding<Bool> {
        Binding(get: { model.actionFailed }, set: { if !$0 { model.dismissFailure() } })
    }
}

/// The active categories to choose from after "Change category" (requirement 27.11).
private struct CategoryChoiceSheet: View {
    let categories: [CategorySnapshot]
    let onChoose: (CategorySnapshot) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List(categories) { category in
                Button { onChoose(category) } label: {
                    HStack(spacing: 12) {
                        CategoryIconView(symbolName: category.symbolName, colorToken: category.colorToken)
                        Text(verbatim: category.name)
                    }
                }
                .foregroundStyle(.primary)
                .accessibilityLabel(category.name)
                .accessibilityIdentifier("activity.category.\(PickerText.tileKey(for: category))")
            }
            .navigationTitle("activity.changeCategory.title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("data.delete.cancel") { dismiss() }
                        .accessibilityIdentifier("activity.changeCategory.cancel")
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("activity.changeCategory")
        }
        .presentationDetents([.medium, .large])
    }
}
