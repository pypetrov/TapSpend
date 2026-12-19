import Foundation
import Testing
@testable import TapSpend

/// Records which payments the router asked about.
private actor Lookups {
    private(set) var ids: [UUID] = []
    func record(_ id: UUID) { ids.append(id) }
}

@MainActor
@Suite("App router")
struct AppRouterTests {
    private let known = UUID()

    private func makeRouter(existing: Set<UUID>? = nil) -> AppRouter {
        let existing = existing ?? [known]
        return AppRouter(expenseExists: { existing.contains($0) })
    }

    @Test func startsOnTheOverviewWithNothingPresented() {
        let router = makeRouter()
        #expect(router.presented == nil)
        #expect(router.bufferedRoute == nil)
        #expect(router.isSceneReady == false)
    }

    @Test func routeBeforeSceneReadyIsBufferedNotPresented() async {
        let router = makeRouter()
        await router.open(.categoryPicker(known))
        #expect(router.presented == nil)
        #expect(router.bufferedRoute == .categoryPicker(known))
    }

    @Test func bufferedRouteIsPresentedOnceWhenSceneBecomesReady() async {
        let router = makeRouter()
        await router.open(.categoryPicker(known))
        await router.sceneDidBecomeReady()
        #expect(router.presented == .categoryPicker(known))
        #expect(router.bufferedRoute == nil)
        // A second ready signal must not bring a consumed route back after dismissal.
        router.dismiss()
        await router.sceneDidBecomeReady()
        #expect(router.presented == nil)
    }

    @Test func newestBufferedRouteWins() async {
        let router = makeRouter()
        await router.open(.settings)
        await router.open(.addExpense)
        await router.sceneDidBecomeReady()
        #expect(router.presented == .addExpense)
    }

    @Test func routeAfterSceneReadyIsPresentedImmediately() async {
        let router = makeRouter()
        await router.sceneDidBecomeReady()
        await router.open(.settings)
        #expect(router.presented == .settings)
        #expect(router.bufferedRoute == nil)
    }

    @Test func sceneDisconnectBuffersRoutesAgain() async {
        let router = makeRouter()
        await router.sceneDidBecomeReady()
        router.sceneDidDisconnect()
        await router.open(.settings)
        #expect(router.presented == nil)
        #expect(router.bufferedRoute == .settings)
    }

    @Test func staleNotificationRouteOpensTheOverview() async {
        let router = makeRouter()
        await router.sceneDidBecomeReady()
        await router.open(.categoryPicker(UUID()))
        #expect(router.presented == nil)
    }

    @Test func staleBufferedRouteOpensTheOverviewWhenSceneBecomesReady() async {
        let router = makeRouter()
        await router.open(.categoryPicker(UUID()))
        await router.sceneDidBecomeReady()
        #expect(router.presented == nil)
        #expect(router.bufferedRoute == nil)
    }

    @Test func staleRouteReplacesAnAlreadyPresentedScreen() async {
        let router = makeRouter()
        await router.sceneDidBecomeReady()
        await router.open(.settings)
        await router.open(.categoryPicker(UUID()))
        #expect(router.presented == nil)
    }

    @Test func pickerWithoutAttachedStoreFallsBackToTheOverview() async {
        let router = AppRouter()
        await router.sceneDidBecomeReady()
        await router.open(.categoryPicker(known))
        #expect(router.presented == nil)
        router.attach { _ in true }
        await router.open(.categoryPicker(known))
        #expect(router.presented == .categoryPicker(known))
    }

    @Test func editRouteOpensTheFormForAnExistingExpenseAndHomeForAStaleOne() async {
        let router = makeRouter()
        await router.sceneDidBecomeReady()
        await router.open(.editExpense(known))
        #expect(router.presented == .editExpense(known))
        #expect(router.sheetRoute == .editExpense(known))
        router.dismiss()
        await router.open(.editExpense(UUID()))
        #expect(router.presented == nil)
    }
    @Test func nonPickerRoutesDoNotQueryTheStore() async {
        let lookups = Lookups()
        let router = AppRouter(expenseExists: { id in await lookups.record(id); return true })
        await router.sceneDidBecomeReady()
        await router.open(.addExpense)
        await router.open(.settings)
        #expect(await lookups.ids.isEmpty)
    }

    @Test func overviewRouteDismissesWhateverIsPresented() async {
        let router = makeRouter()
        await router.sceneDidBecomeReady()
        await router.open(.settings)
        await router.open(.overview)
        #expect(router.presented == nil)
    }

    @Test func presentationKindsMatchTheDestinations() {
        #expect(AppRoute.overview.presentation == .root)
        #expect(AppRoute.addExpense.presentation == .sheet)
        #expect(AppRoute.settings.presentation == .sheet)
        #expect(AppRoute.editExpense(known).presentation == .sheet)
        #expect(AppRoute.categoryPicker(known).presentation == .fullScreen)
    }

    @Test func sheetAndFullScreenBindingsReflectOnlyTheirOwnKind() async {
        let router = makeRouter()
        await router.sceneDidBecomeReady()
        await router.open(.addExpense)
        #expect(router.sheetRoute == .addExpense)
        #expect(router.fullScreenRoute == nil)
        // Clearing the other kind must not dismiss the sheet.
        router.fullScreenRoute = nil
        #expect(router.presented == .addExpense)
        router.sheetRoute = nil
        #expect(router.presented == nil)

        await router.open(.categoryPicker(known))
        #expect(router.fullScreenRoute == .categoryPicker(known))
        #expect(router.sheetRoute == nil)
        router.sheetRoute = nil
        #expect(router.presented == .categoryPicker(known))
        router.fullScreenRoute = nil
        #expect(router.presented == nil)
    }

    @Test func slowCheckCannotOverwriteANewerRoute() async {
        let gate = AsyncStream<Void>.makeStream()
        let router = AppRouter(expenseExists: { _ in
            for await _ in gate.stream { break }
            return true
        })
        await router.sceneDidBecomeReady()
        let slow = Task { @MainActor in await router.open(.categoryPicker(known)) }
        await Task.yield()
        await router.open(.settings)
        #expect(router.presented == .settings)
        gate.continuation.yield()
        await slow.value
        #expect(router.presented == .settings)
    }
}
