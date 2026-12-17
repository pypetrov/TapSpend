import ExpenseCore
import Foundation
import Testing
@testable import TapSpend

/// Requirements 1.3 to 1.8: saved progress, notification refusal and the quick-category choice.
@MainActor
@Suite("Onboarding")
struct OnboardingTests {
    // MARK: - Coordinator: saving, resuming and routing

    @Test func aNewInstallStartsAtThePrivacyStepAndIsNotComplete() {
        let coordinator = OnboardingCoordinator(preferences: TestStore.isolatedPreferences())
        #expect(coordinator.currentStep == .privacy)
        #expect(!coordinator.isComplete)
    }

    @Test func everyCompletedStepIsSavedAtOnce() {
        let preferences = TestStore.isolatedPreferences()
        let coordinator = OnboardingCoordinator(preferences: preferences)
        for (index, step) in OnboardingStep.allCases.enumerated() {
            coordinator.complete(step)
            #expect(preferences.completedOnboardingSteps == index + 1)
        }
    }

    @Test func aRelaunchResumesAtTheFirstIncompleteStep() {
        let preferences = TestStore.isolatedPreferences()
        let first = OnboardingCoordinator(preferences: preferences)
        first.complete(.privacy)
        first.complete(.quickCategories)

        let relaunched = OnboardingCoordinator(preferences: preferences)
        #expect(relaunched.currentStep == .notifications)
        #expect(!relaunched.isComplete)
    }

    @Test func aStepThatIsNotCurrentIsNotSaved() {
        let preferences = TestStore.isolatedPreferences()
        let coordinator = OnboardingCoordinator(preferences: preferences)
        coordinator.complete(.appLock)
        #expect(preferences.completedOnboardingSteps == 0)
        #expect(coordinator.currentStep == .privacy)
    }

    @Test func finishingTheLastStepRoutesEveryLaterLaunchToHome() {
        let preferences = TestStore.isolatedPreferences()
        let coordinator = OnboardingCoordinator(preferences: preferences)
        OnboardingStep.allCases.forEach(coordinator.complete)
        #expect(coordinator.isComplete)
        #expect(OnboardingCoordinator(preferences: preferences).isComplete)
    }

    // MARK: - Notification step

    @Test func grantingPermissionAsksOnceAndReportsGranted() async {
        let center = FakeNotificationCenter(.notDetermined)
        let model = NotificationStepModel(requestAuthorization: { await NotificationClient(center: center).requestAuthorization() })
        #expect(model.phase == .notAsked)
        await model.requestPermission()
        await model.requestPermission()
        #expect(model.phase == .granted)
        #expect(await center.requestedAuthorization == 1)
    }

    @Test func decliningPermissionIsANormalOutcomeThatLetsTheUserContinue() async {
        let center = FakeNotificationCenter(.notDetermined)
        await center.setGrantsOnRequest(false)
        let model = NotificationStepModel(requestAuthorization: { await NotificationClient(center: center).requestAuthorization() })
        await model.requestPermission()
        #expect(model.phase == .denied)

        // The step still completes and saves, like any other.
        let preferences = TestStore.isolatedPreferences()
        preferences.completedOnboardingSteps = OnboardingStep.notifications.rawValue
        let coordinator = OnboardingCoordinator(preferences: preferences)
        coordinator.complete(.notifications)
        #expect(coordinator.currentStep == .automationGuide)
    }

    @Test func missingNotificationClientCountsAsDenied() async throws {
        let controller = try await TestStore.make()
        defer { TestStore.destroy(controller) }
        let dependencies = AppDependencies(
            repository: CoreDataRepository(controller: controller, preferences: TestStore.isolatedPreferences()),
            preferences: TestStore.isolatedPreferences()
        )
        #expect(await dependencies.requestNotificationPermission() == false)
    }

    // MARK: - Quick categories step (real store)

    private func withModel(_ body: (QuickCategoriesModel, CoreDataRepository) async throws -> Void) async throws {
        let controller = try await TestStore.make()
        defer { TestStore.destroy(controller) }
        let repository = CoreDataRepository(controller: controller, preferences: TestStore.isolatedPreferences())
        try await body(QuickCategoriesModel(store: repository), repository)
    }

    @Test func aNewInstallPreselectsTheSuggestedFive() async throws {
        try await withModel { model, _ in
            await model.load()
            #expect(model.phase == .ready)
            #expect(model.selection.ids == CategoryCatalog.suggestedDefaultCategoryIDs)
            #expect(model.canContinue)
        }
    }

    @Test func savingAChoiceChangesTheStoredDefaultSet() async throws {
        try await withModel { model, repository in
            await model.load()
            let removed = CategoryCatalog.suggestedDefaultCategoryIDs[0]
            let added = try #require(CategoryCatalog.category(forKey: "pets")?.id)
            model.toggle(removed)
            model.toggle(added)
            let saved = await model.save()
            #expect(saved)
            let stored = try await repository.quickSets().defaultCategoryIDs
            #expect(stored == model.selection.ids)
            #expect(stored.contains(added) && !stored.contains(removed))
        }
    }

    @Test func anEmptyChoiceCannotBeSaved() async throws {
        try await withModel { model, repository in
            await model.load()
            for id in model.selection.ids { model.toggle(id) }
            #expect(!model.canContinue)
            let saved = await model.save()
            #expect(!saved)
            let stored = try await repository.quickSets().defaultCategoryIDs
            #expect(stored == CategoryCatalog.suggestedDefaultCategoryIDs)
        }
    }

    @Test func aMissingStoreShowsTheRetryStateInsteadOfFailing() async {
        let model = QuickCategoriesModel(store: UnavailableQuickSetStore())
        await model.load()
        #expect(model.phase == .loadFailed)
        #expect(!model.canContinue)
    }

    @Test func existingPendingPaymentsSurviveOnboarding() async throws {
        let controller = try await TestStore.make()
        defer { TestStore.destroy(controller) }
        let repository = CoreDataRepository(controller: controller, preferences: TestStore.isolatedPreferences())
        let receipt = try await repository.capture(
            CapturedPaymentInput(amount: "4.20", merchant: "Kiosk", cardName: "Visa"),
            at: Date(timeIntervalSince1970: 1_800_000_000),
            defaultCurrency: try #require(CurrencyCode(rawValue: "EUR"))
        )
        let model = QuickCategoriesModel(store: repository)
        await model.load()
        #expect(await model.save())
        let pending = try await repository.pending()
        #expect(pending.map(\.id) == [receipt.expense.id])
    }
}
