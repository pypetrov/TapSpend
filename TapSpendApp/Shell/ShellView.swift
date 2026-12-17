import SwiftUI

/// The installed navigation hierarchy: the Overview with the Add and Settings sheets and the
/// full-screen category picker presented over it.
struct ShellView: View {
    let session: AppSession
    let dependencies: AppDependencies

    var body: some View {
        @Bindable var router = session.router
        NavigationStack {
            OverviewView(session: session, dependencies: dependencies)
                .navigationTitle("Overview")
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Settings", systemImage: "gearshape") {
                            Task { await router.open(.settings) }
                        }
                        .accessibilityIdentifier("shell.settings")
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Add expense", systemImage: "plus") {
                            Task { await router.open(.addExpense) }
                        }
                        .accessibilityIdentifier("shell.add")
                    }
                }
        }
        .sheet(item: $router.sheetRoute) { route in
            destination(for: route)
        }
        .fullScreenCover(item: $router.fullScreenRoute) { route in
            destination(for: route)
        }
        // The scene is ready once the hierarchy above exists; this releases a buffered route.
        .task { await router.sceneDidBecomeReady() }
    }

    @ViewBuilder
    private func destination(for route: AppRoute) -> some View {
        switch route {
        case .addExpense:
            AddExpensePlaceholderView(session: session)
        case .settings:
            SettingsPlaceholderView(session: session, dependencies: dependencies)
        case .categoryPicker(let id):
            CategoryPickerPlaceholderView(session: session, expenseID: id)
        case .overview:
            EmptyView()
        }
    }
}

extension AppRoute: Identifiable {
    var id: Self { self }
}
