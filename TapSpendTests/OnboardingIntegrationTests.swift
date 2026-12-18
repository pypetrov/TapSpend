import ExpenseCore
import Foundation
import Testing
@testable import TapSpend

/// Requirements 1.2, 1.4 to 1.6 and 1.8 on a real store and preferences, across simulated relaunches.
/// The step logic itself is in `OnboardingTests`; these tests check that what it saves is what the
/// next launch finds.
@MainActor
@Suite("Onboarding integration")
struct OnboardingIntegrationTests {
    @Test(arguments: Array(0...OnboardingStep.count))
    func aRelaunchAfterAnySavedStepResumesAtTheFirstIncompleteOne(completed: Int) async throws {
        let rig = try await CaptureRig.make()
        defer { rig.destroy() }
        rig.makeOnboarding().complete(firstSteps: completed)
        try await rig.relaunch()
        let resumed = rig.makeOnboarding()
        #expect(resumed.currentStep == OnboardingStep(rawValue: completed))
        #expect(resumed.isComplete == (completed == OnboardingStep.count))
    }

    @Test func theQuickCategoriesChosenBeforeTheAppClosedAreStillSelectedOnResume() async throws {
        let rig = try await CaptureRig.make()
        defer { rig.destroy() }
        let step = await rig.quickSetEditor(for: .defaultSet)
        let pets = try #require(CategoryCatalog.category(forKey: "pets")?.id)
        await step.toggle(CategoryCatalog.suggestedDefaultCategoryIDs[0])
        await step.toggle(pets)
        let chosen = step.selected.map(\.id)
        rig.makeOnboarding().complete(firstSteps: 1)
        try await rig.relaunch()
        let resumed = await rig.quickSetEditor(for: .defaultSet)
        #expect(rig.makeOnboarding().currentStep == .quickCategories)
        #expect(resumed.selected.map(\.id) == chosen)
    }

    @Test func refusingNotificationsContinuesToTheGuideAndIsNotAskedAgainAfterARelaunch() async throws {
        let rig = try await CaptureRig.make(permission: .notDetermined, foreground: .unavailable)
        defer { rig.destroy() }
        await rig.center.setGrantsOnRequest(false)
        let dependencies = rig.dependencies
        let coordinator = rig.makeOnboarding()
        coordinator.complete(firstSteps: 2)
        #expect(coordinator.currentStep == .notifications)
        let step = NotificationStepModel(requestAuthorization: { await dependencies.requestNotificationPermission() })
        await step.requestPermission()
        #expect(step.phase == .denied)
        coordinator.complete(.notifications)
        #expect(coordinator.currentStep == .automationGuide)
        try await rig.relaunch()
        #expect(rig.makeOnboarding().currentStep == .automationGuide)
        #expect(await rig.center.requestedAuthorization == 1)
    }

    @Test func paymentsStillWaitInThePendingInboxAfterNotificationsWereRefused() async throws {
        let rig = try await CaptureRig.make(permission: .notDetermined, foreground: .unavailable)
        defer { rig.destroy() }
        await rig.center.setGrantsOnRequest(false)
        let dependencies = rig.dependencies
        let step = NotificationStepModel(requestAuthorization: { await dependencies.requestNotificationPermission() })
        await step.requestPermission()
        await rig.center.setPermission(.denied)
        let payment = try await rig.log()
        #expect(await rig.center.addCount == 0)
        #expect(try await rig.pending().map(\.id) == [payment.expense.id])
    }

    @Test func aNewInstallThatNeverSignedInCapturesCategorizesAndRecordsPayments() async throws {
        let rig = try await CaptureRig.make()
        defer { rig.destroy() }
        #expect(rig.preferences.completedOnboardingSteps == 0)
        let captured = try await rig.log()
        try await rig.repository.assign(categoryID: rig.someCategoryID, to: captured.expense.id, at: Date())
        let manual = try await rig.repository.saveManual(
            ExpenseDraft(money: Money(amount: 3, currency: .eur), categoryID: rig.someCategoryID, paymentDate: Date()),
            at: Date()
        )
        let stored = try await rig.repository.query(ExpenseQuery())
        #expect(Set(stored.map(\.id)) == [captured.expense.id, manual.id])
        #expect(try await rig.pending().isEmpty)
    }

    @Test func finishingOnboardingOpensHomeOnEveryLaterLaunch() async throws {
        let rig = try await CaptureRig.make()
        defer { rig.destroy() }
        rig.makeOnboarding().complete(firstSteps: OnboardingStep.count)
        for _ in 0..<2 {
            try await rig.relaunch()
            #expect(rig.makeOnboarding().isComplete)
        }
    }
}
