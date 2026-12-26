import Foundation
import Observation

/// Decides which screen is on top. It lives for the whole process and is created before the
/// store opens, so a route that arrives while the app is still launching is not lost: it is kept
/// until SwiftUI reports that the scene has installed its navigation hierarchy.
@MainActor
@Observable
final class AppRouter {
    /// Answers whether a payment still exists. Attached once the store is open.
    typealias ExpenseExists = @Sendable (UUID) async -> Bool

    /// The route currently shown over the selected tab, or nil when the tab is on its own.
    private(set) var presented: AppRoute?
    /// The selected tab. The app opens on Home (requirement 27.2).
    var selectedTab: AppTab = .home
    /// The latest drill-down for the Activity tab (requirement 34), and a counter that changes with every one, so
    /// the same focus twice in a row is still applied again.
    private(set) var activityFocus: ActivityFocus?
    private(set) var activityFocusCount = 0
    /// A route received before the scene was ready (or before it could be checked).
    private(set) var bufferedRoute: AppRoute?
    private(set) var isSceneReady = false

    @ObservationIgnored private var expenseExists: ExpenseExists?
    /// Incremented for every request so a slow check cannot overwrite a newer route.
    @ObservationIgnored private var requestCounter = 0

    init(expenseExists: ExpenseExists? = nil) {
        self.expenseExists = expenseExists
    }

    func attach(expenseExists: @escaping ExpenseExists) {
        self.expenseExists = expenseExists
    }

    /// The route to show as a sheet, if any. Setting it to nil dismisses.
    var sheetRoute: AppRoute? {
        get { presented?.presentation == .sheet ? presented : nil }
        set { if newValue == nil, presented?.presentation == .sheet { presented = nil } }
    }

    /// The route to show full screen, if any. Setting it to nil dismisses.
    var fullScreenRoute: AppRoute? {
        get { presented?.presentation == .fullScreen ? presented : nil }
        set { if newValue == nil, presented?.presentation == .fullScreen { presented = nil } }
    }

    /// Asks to show a route. Before the scene is ready the newest route is kept instead.
    func open(_ route: AppRoute) async {
        requestCounter += 1
        let request = requestCounter
        guard isSceneReady else {
            bufferedRoute = route
            return
        }
        await present(route, request: request)
    }

    /// Called when the root view has appeared. Shows the buffered route, if there is one.
    func sceneDidBecomeReady() async {
        isSceneReady = true
        guard let route = bufferedRoute else { return }
        bufferedRoute = nil
        requestCounter += 1
        await present(route, request: requestCounter)
    }

    /// Called when the scene goes away. Later routes are kept again until it returns.
    func sceneDidDisconnect() {
        isSceneReady = false
    }

    func dismiss() {
        presented = nil
    }

    private func present(_ route: AppRoute, request: Int) async {
        let resolved = await resolve(route)
        // A newer request arrived while this one was being checked; it wins.
        guard request == requestCounter else { return }
        switch resolved {
        case .overview:
            selectedTab = .home
            presented = nil
        case .tab(let tab):
            selectedTab = tab
            presented = nil
        case .activity(let focus):
            activityFocus = focus
            activityFocusCount += 1
            selectedTab = .activity
            presented = nil
        default:
            presented = resolved
        }
    }

    /// A payment that no longer exists opens the Home screen instead (requirement 9.5).
    private func resolve(_ route: AppRoute) async -> AppRoute {
        switch route {
        case .categoryPicker(let id), .editExpense(let id):
            guard let expenseExists, await expenseExists(id) else { return .overview }
            return route
        case .overview, .tab, .addExpense, .activity:
            return route
        }
    }
}
