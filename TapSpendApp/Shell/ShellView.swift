import SwiftUI

/// The installed navigation hierarchy: four tabs, the Add and edit expense sheets and the
/// full-screen category picker presented over the selected tab.
struct ShellView: View {
    let session: AppSession
    let dependencies: AppDependencies
    @State private var fixtureReport = PickerFixture.Report()
    /// The period, card and category filters shared by Activity and Insights (requirement 28.1).
    @State private var filter: OverviewFilterModel

    init(session: AppSession, dependencies: AppDependencies) {
        self.session = session
        self.dependencies = dependencies
        _filter = State(initialValue: OverviewFilterModel(
            store: CatalogFilterOptions(dependencies: dependencies), newRangeDates: UITestLaunch.newCustomRangeDates))
    }

    var body: some View {
        @Bindable var router = session.router
        TabView(selection: $router.selectedTab) {
            Tab("Home", systemImage: "house", value: AppTab.home) {
                NavigationStack {
                    OverviewView(session: session, dependencies: dependencies)
                        .navigationTitle("Overview")
                        .toolbar {
                            ToolbarItem(placement: .topBarTrailing) {
                                Button("Add expense", systemImage: "plus") {
                                    Task { await router.open(.addExpense) }
                                }
                                .accessibilityIdentifier("shell.add")
                            }
                        }
                }
            }
            Tab("Activity", systemImage: "list.bullet", value: AppTab.activity) {
                ActivityScreen(session: session, dependencies: dependencies, filter: filter)
            }
            Tab("Insights", systemImage: "chart.pie", value: AppTab.insights) {
                NavigationStack {
                    ContentUnavailableView("Insights", systemImage: "chart.pie")
                        .navigationTitle("Insights")
                        .accessibilityIdentifier("insights.placeholder")
                }
            }
            Tab("Settings", systemImage: "gearshape", value: AppTab.settings) {
                SettingsPlaceholderView(session: session, dependencies: dependencies)
            }
        }
        // The shared filters follow the store, the clock and time away, whichever tab shows them.
        .task { await filter.observe() }
        .task { await filter.followClock(notificationSignals(named: UIApplication.significantTimeChangeNotification)) }
        .task(id: session.activationCount) { filter.refreshPeriod() }
        .safeAreaInset(edge: .bottom, spacing: 0) { UndoBanner(center: session.undo) }
        .sheet(item: $router.sheetRoute) { route in
            destination(for: route)
        }
        .fullScreenCover(item: $router.fullScreenRoute) { route in
            destination(for: route)
        }
        #if DEBUG
        .overlay(alignment: .bottom) { PickerFixtureDiagnostics(report: fixtureReport).allowsHitTesting(false) }
        .overlay(alignment: .bottomLeading) {
            if StoredExpenseDiagnostics.isRequested {
                StoredExpenseDiagnostics(session: session, repository: dependencies.repository)
            }
        }
        #endif
        // The scene is ready once the hierarchy above exists; this releases a buffered route.
        .task {
            await router.sceneDidBecomeReady()
            await InsightsFixture.seedIfRequested(in: dependencies, report: fixtureReport)
            await PickerFixture.openIfRequested(on: router, dependencies: dependencies, report: fixtureReport)
            #if DEBUG
            // The fixture stores its payments behind the session's back; tell the screens that read the store.
            session.dataDidChange()
            #endif
        }
    }

    private func expenseForm(_ mode: ExpenseFormModel.Mode) -> some View {
        ExpenseFormScreen(
            mode: mode, dependencies: dependencies,
            onDataChanged: { session.dataDidChange() }, onClose: { session.router.dismiss() }
        )
    }
    @ViewBuilder
    private func destination(for route: AppRoute) -> some View {
        switch route {
        case .addExpense:
            expenseForm(.add)
        case .editExpense(let id):
            expenseForm(.edit(id))
        case .categoryPicker(let id):
            CategoryPickerScreen(
                expenseID: id, dependencies: dependencies,
                onDataChanged: { session.dataDidChange() }, onClose: { session.router.dismiss() },
                onDiscarded: { session.offerUndoOfDiscard(of: $0, using: dependencies.repository) }
            )
        case .overview, .tab:
            EmptyView()
        }
    }
}

extension AppRoute: Identifiable {
    var id: Self { self }
}
