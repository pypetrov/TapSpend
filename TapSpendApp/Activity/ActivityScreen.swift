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
    /// The pages pushed over the list. A path, not an `isPresented` flag: a drill-down must pop the Pending Inbox while
    /// it switches tabs, and setting the flag to false then did not pop it on iOS 26 (CI run 52011852855).
    @State private var path: [ActivityPage] = []
    @State private var deleting: HistoryRow?
    @State private var changing: HistoryRow?
    /// The router's drill-down count this screen has applied, so each drill-down is applied once (requirement 34).
    @State private var appliedFocusCount = 0
    /// Changes for every applied drill-down; the list scrolls to its top then (34.8).
    @State private var scrollToTopCount = 0
    private static let topID = "activity.top"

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
        NavigationStack(path: $path) {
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
            .navigationDestination(for: ActivityPage.self) { _ in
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
        // `task`, not `onChange`: the tab's content is built the first time it is shown, which a drill-down can be.
        // On the stack, not its root page: the root is hidden under a pushed Pending Inbox and was not updated there.
        .task(id: session.router.activityFocusCount) { applyFocus() }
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
        ScrollViewReader { proxy in
            sections
                .onChange(of: scrollToTopCount) { proxy.scrollTo(Self.topID, anchor: .top) }
        }
    }
    private var sections: some View {
        List {
            // The first row carries the top id, so a drill-down can show the list from the top.
            if pending.count > 0 {
                Section { pendingLink.listRowInsets(.init()).listRowBackground(Color.clear).id(Self.topID) }
            }
            if model.chart != nil {
                Section { ActivityChartRow(model: model).id(pending.count > 0 ? "activity.chart.row" : Self.topID) }
            }
            if model.days.isEmpty {
                // Only with a selection: the chart and its chip must stay, so the selection can be cleared.
                Section {
                    Text(model.isSearching ? LocalizedStringKey("activity.chart.selection.noMatches") : LocalizedStringKey("activity.chart.selection.empty"))
                        .textRole(.body, level: .secondary)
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
            PendingBannerView(count: pending.count, identifier: "activity.pending") { path = [.pendingInbox] }
                .padding(.horizontal)
        }
    }

    /// Applies the router's newest drill-down: the filters to the shared Filter_State, the search and selection to the
    /// list, then the Pending Inbox or the top of the list (requirements 34.1 to 34.9).
    private func applyFocus() {
        let count = session.router.activityFocusCount
        guard count > appliedFocusCount, let focus = session.router.activityFocus else { return }
        appliedFocusCount = count
        filter.apply(focus)
        model.focus(focus, query: filter.query)
        path = focus.opensPendingInbox ? [.pendingInbox] : []
        if !focus.opensPendingInbox { scrollToTopCount += 1 }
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

/// A page pushed over the Activity list.
enum ActivityPage: Hashable {
    case pendingInbox
}
