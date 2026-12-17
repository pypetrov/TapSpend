import ExpenseCore
import Foundation
import Testing
@testable import TapSpend

private struct OpenFailure: Error, CustomStringConvertible {
    let description: String
}

@MainActor
private final class OpenerProbe {
    var attempts = 0
    var failuresRemaining: Int
    var opened: [PersistenceController] = []
    init(failures: Int) { failuresRemaining = failures }

    func open() async throws -> AppDependencies {
        attempts += 1
        if failuresRemaining > 0 {
            failuresRemaining -= 1
            throw PersistenceError.storeUnavailable("disk unreadable")
        }
        let controller = try await TestStore.make()
        opened.append(controller)
        return AppDependencies(
            repository: CoreDataRepository(controller: controller, preferences: TestStore.isolatedPreferences()),
            preferences: TestStore.isolatedPreferences(),
            controller: controller
        )
    }

    func cleanUp() { opened.forEach(TestStore.destroy) }
}

@MainActor
@Suite("App bootstrap and session")
struct AppBootstrapTests {
    @Test func successfulOpenReachesReadyWithDependencies() async {
        let probe = OpenerProbe(failures: 0)
        defer { probe.cleanUp() }
        let bootstrapper = AppBootstrapper(opener: { try await probe.open() })
        #expect(bootstrapper.state == .loading)
        await bootstrapper.start()
        #expect(bootstrapper.state == .ready)
        #expect(bootstrapper.dependencies != nil)
    }

    @Test func openFailureShowsTheReasonAndKeepsNoDependencies() async {
        let probe = OpenerProbe(failures: 1)
        defer { probe.cleanUp() }
        let bootstrapper = AppBootstrapper(opener: { try await probe.open() })
        await bootstrapper.start()
        #expect(bootstrapper.state == .failed(PersistenceError.storeUnavailable("disk unreadable").description))
        #expect(bootstrapper.dependencies == nil)
    }

    @Test func retryAfterFailureOpensTheStore() async {
        let probe = OpenerProbe(failures: 2)
        defer { probe.cleanUp() }
        let bootstrapper = AppBootstrapper(opener: { try await probe.open() })
        await bootstrapper.start()
        await bootstrapper.retry()
        guard case .failed = bootstrapper.state else {
            Issue.record("expected the second attempt to fail too")
            return
        }
        await bootstrapper.retry()
        #expect(bootstrapper.state == .ready)
        #expect(probe.attempts == 3)
    }

    @Test func startingAgainWhenReadyDoesNotReopenTheStore() async {
        let probe = OpenerProbe(failures: 0)
        defer { probe.cleanUp() }
        let bootstrapper = AppBootstrapper(opener: { try await probe.open() })
        await bootstrapper.start()
        await bootstrapper.start()
        await bootstrapper.retry()
        #expect(probe.attempts == 1)
    }

    @Test func overlappingStartsOpenTheStoreOnce() async {
        let probe = OpenerProbe(failures: 0)
        defer { probe.cleanUp() }
        let bootstrapper = AppBootstrapper(opener: { try await probe.open() })
        async let first: Void = bootstrapper.start()
        async let second: Void = bootstrapper.start()
        _ = await (first, second)
        #expect(probe.attempts == 1)
        #expect(bootstrapper.state == .ready)
    }

    @Test func sessionAttachesTheRepositoryToTheRouter() async throws {
        let probe = OpenerProbe(failures: 0)
        defer { probe.cleanUp() }
        let session = AppSession(bootstrapper: AppBootstrapper(opener: { try await probe.open() }))
        await session.start()
        let repository = try #require(session.bootstrapper.dependencies?.repository)
        let receipt = try await repository.capture(
            CapturedPaymentInput(amount: "12.50", merchant: "Cafe", cardName: "Visa"),
            at: Date(timeIntervalSince1970: 1_800_000_000),
            defaultCurrency: try #require(CurrencyCode(rawValue: "EUR"))
        )
        await session.router.sceneDidBecomeReady()
        await session.router.open(.categoryPicker(receipt.expense.id))
        #expect(session.router.presented == .categoryPicker(receipt.expense.id))
        await session.router.open(.categoryPicker(UUID()))
        #expect(session.router.presented == nil)
    }

    @Test func activationAfterFailureRetriesTheStore() async {
        let probe = OpenerProbe(failures: 1)
        defer { probe.cleanUp() }
        let session = AppSession(bootstrapper: AppBootstrapper(opener: { try await probe.open() }))
        await session.start()
        guard case .failed = session.bootstrapper.state else {
            Issue.record("expected the first open to fail")
            return
        }
        await session.sceneBecameActive()
        #expect(session.bootstrapper.state == .ready)
        #expect(probe.attempts == 2)
    }

    @Test func activationWhenReadyDoesNotReopenButChangesTheRefreshToken() async {
        let probe = OpenerProbe(failures: 0)
        defer { probe.cleanUp() }
        let session = AppSession(bootstrapper: AppBootstrapper(opener: { try await probe.open() }))
        await session.start()
        let before = session.refreshToken
        await session.sceneBecameActive()
        #expect(probe.attempts == 1)
        #expect(session.activationCount == 1)
        #expect(session.refreshToken != before)
    }

    @Test func dataChangesChangeTheRefreshToken() {
        let session = AppSession(bootstrapper: AppBootstrapper(opener: { throw OpenFailure(description: "unused") }))
        let before = session.refreshToken
        session.dataDidChange()
        #expect(session.dataRevision == 1)
        #expect(session.refreshToken != before)
    }
}
