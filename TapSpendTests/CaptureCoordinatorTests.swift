import ExpenseCore
import Foundation
import Testing
@testable import TapSpend

/// Records the order in which the coordinator touches its collaborators.
private actor Journal {
    private(set) var entries: [String] = []
    func add(_ entry: String) { entries.append(entry) }
}

/// A real repository that reports when `capture` has returned.
private struct RecordingRepository: ExpenseRepository {
    let base: CoreDataRepository
    let journal: Journal
    func capture(_ input: CapturedPaymentInput, at date: Date, defaultCurrency: CurrencyCode) async throws -> CaptureReceipt {
        let receipt = try await base.capture(input, at: date, defaultCurrency: defaultCurrency)
        await journal.add("persisted")
        return receipt
    }
    func expense(id: UUID) async throws -> ExpenseSnapshot? { try await base.expense(id: id) }
    func query(_ query: ExpenseQuery) async throws -> [ExpenseSnapshot] { try await base.query(query) }
    func pending() async throws -> [ExpenseSnapshot] { try await base.pending() }
    func saveManual(_ draft: ExpenseDraft, at date: Date) async throws -> ExpenseSnapshot { try await base.saveManual(draft, at: date) }
    func update(_ draft: ExpenseDraft, at date: Date) async throws -> ExpenseSnapshot { try await base.update(draft, at: date) }
    func assign(categoryID: UUID, to expenseID: UUID, at date: Date) async throws { try await base.assign(categoryID: categoryID, to: expenseID, at: date) }
    func apply(_ edit: PendingPaymentEdit, to expenseID: UUID, at date: Date) async throws { try await base.apply(edit, to: expenseID, at: date) }
    func delete(id: UUID) async throws { try await base.delete(id: id) }
    func discard(id: UUID) async throws -> ExpenseSnapshot { try await base.discard(id: id) }
    func restore(_ snapshot: ExpenseSnapshot) async throws { try await base.restore(snapshot) }
}

/// A repository whose capture always fails.
private struct FailingRepository: ExpenseRepository {
    func capture(_ input: CapturedPaymentInput, at date: Date, defaultCurrency: CurrencyCode) async throws -> CaptureReceipt { throw TestFailure() }
    func expense(id: UUID) async throws -> ExpenseSnapshot? { nil }
    func query(_ query: ExpenseQuery) async throws -> [ExpenseSnapshot] { [] }
    func pending() async throws -> [ExpenseSnapshot] { [] }
    func saveManual(_ draft: ExpenseDraft, at date: Date) async throws -> ExpenseSnapshot { throw TestFailure() }
    func update(_ draft: ExpenseDraft, at date: Date) async throws -> ExpenseSnapshot { throw TestFailure() }
    func assign(categoryID: UUID, to expenseID: UUID, at date: Date) async throws { throw TestFailure() }
    func apply(_ edit: PendingPaymentEdit, to expenseID: UUID, at date: Date) async throws { throw TestFailure() }
    func delete(id: UUID) async throws { throw TestFailure() }
    func discard(id: UUID) async throws -> ExpenseSnapshot { throw TestFailure() }
    func restore(_ snapshot: ExpenseSnapshot) async throws { throw TestFailure() }
}

/// Records routes, and whether the payment was already stored when the route arrived.
@MainActor
private final class RouterSpy: CaptureRouting {
    let journal: Journal
    let repository: (any ExpenseRepository)?
    private(set) var routes: [AppRoute] = []
    private(set) var existedWhenOpened: [Bool] = []
    init(journal: Journal, repository: (any ExpenseRepository)? = nil) {
        self.journal = journal
        self.repository = repository
    }
    func open(_ route: AppRoute) async {
        routes.append(route)
        if case .categoryPicker(let id) = route, let repository {
            existedWhenOpened.append((try? await repository.expense(id: id)) != nil)
        }
        await journal.add("route")
    }
}

private struct NotifierSpy: FallbackNotifying {
    let journal: Journal
    var failure: Error?
    func postPendingPaymentNotification(for expense: ExpenseSnapshot, presentation: CapturePresentation) async throws {
        await journal.add("notify:\(expense.id.uuidString)")
        if let failure { throw failure }
    }
}

@MainActor
private final class EventLog {
    var events: [DiagnosticEvent] = []
}

@MainActor
@Suite("Capture coordinator")
struct CaptureCoordinatorTests {
    private let fixedNow = Date(timeIntervalSince1970: 1_800_000_123)
    private let us = MoneyFormatter(locale: Locale(identifier: "en_US"))

    /// Everything a test needs, built on a real temporary store.
    private struct Rig {
        let controller: PersistenceController
        let repository: RecordingRepository
        let journal: Journal
        let router: RouterSpy
        let events: EventLog
        let coordinator: CaptureCoordinator
    }

    private func makeRig(
        state: ForegroundState,
        continuation: @escaping @MainActor (Journal) async throws -> Void = { _ in },
        notifierFailure: Error? = nil
    ) async throws -> Rig {
        let controller = try await TestStore.make()
        let journal = Journal()
        let repository = RecordingRepository(base: CoreDataRepository(controller: controller, preferences: TestStore.isolatedPreferences()), journal: journal)
        let router = RouterSpy(journal: journal, repository: repository)
        let events = EventLog()
        let now = fixedNow
        let coordinator = CaptureCoordinator(
            repository: { repository },
            router: router,
            foregroundState: { state },
            continueInForeground: {
                await journal.add("continue")
                try await continuation(journal)
            },
            notifier: NotifierSpy(journal: journal, failure: notifierFailure),
            clock: { now },
            defaultCurrency: { .eur },
            log: { events.events.append($0) }
        )
        return Rig(controller: controller, repository: repository, journal: journal,
                   router: router, events: events, coordinator: coordinator)
    }

    private let lidl = CapturedPaymentInput(amount: "12.50", merchant: "Lidl", cardName: "UBB Visa", walletLabel: "Groceries")

    @Test func persistsBeforeRoutingAndBeforeForegroundRequest() async throws {
        let rig = try await makeRig(state: .canContinue)
        defer { TestStore.destroy(rig.controller) }
        let outcome = try await rig.coordinator.capture(lidl)
        #expect(await rig.journal.entries == ["persisted", "route", "continue"])
        #expect(rig.router.existedWhenOpened == [true])
        #expect(rig.router.routes == [.categoryPicker(outcome.expenseID)])
        #expect(outcome.delivery == .continuedInForeground)
    }

    @Test func storesAPendingExpenseWithClockTimeAndDefaultCurrency() async throws {
        let rig = try await makeRig(state: .active)
        defer { TestStore.destroy(rig.controller) }
        let outcome = try await rig.coordinator.capture(lidl)
        let stored = try #require(try await rig.repository.expense(id: outcome.expenseID))
        #expect(stored.categoryID == nil)
        #expect(stored.paymentDate == fixedNow)
        #expect(stored.money == Money(amount: Decimal(string: "12.5")!, currency: .eur))
        #expect(stored.merchant == "Lidl")
        #expect(try await rig.repository.pending().count == 1)
    }

    @Test func alreadyForegroundRoutesWithoutContinuationOrNotification() async throws {
        let rig = try await makeRig(state: .active)
        defer { TestStore.destroy(rig.controller) }
        let outcome = try await rig.coordinator.capture(lidl)
        #expect(await rig.journal.entries == ["persisted", "route"])
        #expect(outcome.delivery == .alreadyForeground)
    }

    @Test func deniedContinuationFallsBackToNotificationForTheSameExpense() async throws {
        let rig = try await makeRig(state: .canContinue, continuation: { _ in throw TestFailure() })
        defer { TestStore.destroy(rig.controller) }
        let outcome = try await rig.coordinator.capture(lidl)
        #expect(await rig.journal.entries == ["persisted", "route", "continue", "notify:\(outcome.expenseID.uuidString)"])
        #expect(outcome.delivery == .notified)
        #expect(rig.events.events.contains(.foregroundUnavailable))
        // The payment is still stored.
        #expect(try await rig.repository.expense(id: outcome.expenseID) != nil)
    }

    @Test func unavailableTransitionNotifiesWithoutRequestingContinuation() async throws {
        let rig = try await makeRig(state: .unavailable)
        defer { TestStore.destroy(rig.controller) }
        let outcome = try await rig.coordinator.capture(lidl)
        #expect(await rig.journal.entries == ["persisted", "route", "notify:\(outcome.expenseID.uuidString)"])
        #expect(outcome.delivery == .notified)
    }

    @Test func notificationFailureStillKeepsAndReportsTheCapture() async throws {
        let rig = try await makeRig(state: .unavailable, notifierFailure: TestFailure())
        defer { TestStore.destroy(rig.controller) }
        let outcome = try await rig.coordinator.capture(lidl)
        #expect(outcome.delivery == .notificationFailed)
        #expect(try await rig.repository.pending().map(\.id) == [outcome.expenseID])
        #expect(rig.events.events.contains { if case .notificationPostFailed = $0 { true } else { false } })
    }

    @Test func dialogStatesFormattedAmountAndMerchant() async throws {
        let rig = try await makeRig(state: .active)
        defer { TestStore.destroy(rig.controller) }
        let outcome = try await rig.coordinator.capture(lidl)
        let text = CaptureText(CapturePresentation(
            money: Money(amount: Decimal(string: "12.5")!, currency: .eur),
            merchant: "Lidl", cardName: "UBB Visa", formatter: MoneyFormatter()))
        #expect(CaptureText(outcome.presentation).dialog == text.dialog)
        #expect(CaptureText(outcome.presentation).dialog.contains("Lidl"))
    }

    @Test func missingAndInvalidFieldsStillCaptureWithPlaceholders() async throws {
        let rig = try await makeRig(state: .active)
        defer { TestStore.destroy(rig.controller) }
        let outcome = try await rig.coordinator.capture(CapturedPaymentInput(amount: "abc", merchant: nil, cardName: nil, walletLabel: nil))
        let text = CaptureText(outcome.presentation)
        #expect(text.dialog == "Logged Amount needs review at Unknown merchant")
        let stored = try #require(try await rig.repository.expense(id: outcome.expenseID))
        #expect(stored.money == nil)
        #expect(stored.rawAmountText == "abc")
        #expect(await rig.journal.entries == ["persisted", "route"])
    }

    @Test func diagnosticsCarryNoFinancialText() async throws {
        let rig = try await makeRig(state: .unavailable)
        defer { TestStore.destroy(rig.controller) }
        _ = try await rig.coordinator.capture(lidl)
        let text = rig.events.events.map(\.message).joined(separator: " ")
        for secret in ["12.5", "Lidl", "UBB"] { #expect(!text.contains(secret)) }
    }

    @Test func unavailableStoreThrowsWithoutRoutingForegroundOrNotification() async throws {
        let journal = Journal()
        let router = RouterSpy(journal: journal)
        let events = EventLog()
        let coordinator = CaptureCoordinator(
            repository: { throw PersistenceError.storeUnavailable("locked") },
            router: router,
            foregroundState: { .canContinue },
            continueInForeground: { await journal.add("continue") },
            notifier: NotifierSpy(journal: journal),
            log: { events.events.append($0) }
        )
        await #expect(throws: CaptureError.storeUnavailable) { try await coordinator.capture(lidl) }
        #expect(await journal.entries.isEmpty)
        #expect(router.routes.isEmpty)
        #expect(events.events.contains { if case .storeOpenFailed = $0 { true } else { false } })
    }

    @Test func saveFailureThrowsWithoutRoutingForegroundOrNotification() async throws {
        let journal = Journal()
        let router = RouterSpy(journal: journal)
        let coordinator = CaptureCoordinator(
            repository: { FailingRepository() },
            router: router,
            foregroundState: { .canContinue },
            continueInForeground: { await journal.add("continue") },
            notifier: NotifierSpy(journal: journal)
        )
        await #expect(throws: CaptureError.saveFailed) { try await coordinator.capture(lidl) }
        #expect(await journal.entries.isEmpty)
        #expect(router.routes.isEmpty)
    }

    @Test func errorMessagesAreLocalized() {
        for error in [CaptureError.storeUnavailable, .saveFailed] {
            let message = error.errorDescription ?? ""
            #expect(!message.isEmpty && !message.hasPrefix("capture.error"))
        }
    }

    @Test func noOpNotifierDoesNotThrow() async throws {
        let expense = ExpenseSnapshot(paymentDate: fixedNow)
        try await NoOpFallbackNotifier().postPendingPaymentNotification(
            for: expense, presentation: CapturePresentation(money: nil, merchant: nil, cardName: nil))
    }

    @Test func overlappingSessionStartsShareOneStoreOpen() async throws {
        let counter = OpenCounter()
        let bootstrapper = AppBootstrapper(opener: {
            await counter.hit()
            try await Task.sleep(for: .milliseconds(50))
            let controller = try await TestStore.make()
            return AppDependencies(repository: CoreDataRepository(controller: controller, preferences: TestStore.isolatedPreferences()),
                                   preferences: TestStore.isolatedPreferences(), controller: controller)
        })
        let session = AppSession(bootstrapper: bootstrapper)
        async let a = session.repositoryWhenReady()
        async let b = session.repositoryWhenReady()
        _ = try await (a, b)
        #expect(await counter.count == 1)
        if let controller = bootstrapper.dependencies?.controller { TestStore.destroy(controller) }
    }

    @Test func sessionReportsUnavailableStoreInsteadOfReturningARepository() async {
        let session = AppSession(bootstrapper: AppBootstrapper(opener: { throw PersistenceError.storeUnavailable("x") }))
        await #expect(throws: PersistenceError.self) { try await session.repositoryWhenReady() }
    }
}

private actor OpenCounter {
    private(set) var count = 0
    func hit() { count += 1 }
}
