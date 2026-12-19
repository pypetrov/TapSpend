import ExpenseCore
import Foundation
import Testing
@testable import TapSpend
/// Requirements 11.2 and 12.7: the pending list and count follow the store by themselves, with no
/// reload signal from the app, when a payment is captured, discarded or restored.
@MainActor
@Suite("Pending overview model")
struct PendingOverviewModelTests {
    private func withModel(_ body: (PendingOverviewModel, CategoryFixture) async throws -> Void) async throws {
        let fixture = try await CategoryFixture.make()
        defer { fixture.destroy() }
        let model = PendingOverviewModel(store: LivePendingStore(expenses: fixture.repository, catalog: fixture.repository))
        try await observing({ await model.observe() }, during: {
            try await body(model, fixture)
        })
    }
    private func capture(_ merchant: String, in fixture: CategoryFixture, at date: Date = Date()) async throws -> ExpenseSnapshot {
        try await fixture.repository.capture(
            CapturedPaymentInput(amount: "10.00", merchant: merchant, cardName: "Visa"), at: date, defaultCurrency: .eur
        ).expense
    }
    @Test func startsEmptyOnANewInstall() async throws {
        try await withModel { model, _ in
            #expect(model.count == 0)
            #expect(model.pending.isEmpty)
        }
    }
    @Test func followsCaptureDiscardAndRestoreWithoutAReloadSignal() async throws {
        try await withModel { model, fixture in
            let payment = try await capture("Lidl", in: fixture)
            #expect(await eventually { model.count == 1 })
            let stored = try await fixture.repository.discard(id: payment.id)
            #expect(await eventually { model.count == 0 })
            try await fixture.repository.restore(stored)
            #expect(await eventually { model.pending.map(\.id) == [payment.id] })
        }
    }
    @Test func listsPendingPaymentsOldestFirst() async throws {
        try await withModel { model, fixture in
            let newer = try await capture("Newer", in: fixture, at: Date(timeIntervalSince1970: 2_000))
            let older = try await capture("Older", in: fixture, at: Date(timeIntervalSince1970: 1_000))
            #expect(await eventually { model.count == 2 })
            #expect(model.pending.map(\.id) == [older.id, newer.id])
        }
    }
    @Test func aPaymentFiledUnderACategoryNoLongerCounts() async throws {
        try await withModel { model, fixture in
            let payment = try await capture("Lidl", in: fixture)
            #expect(await eventually { model.count == 1 })
            try await fixture.repository.assign(categoryID: fixture.builtIn("food").id, to: payment.id, at: Date())
            #expect(await eventually { model.count == 0 })
        }
    }
}
