import ExpenseCore
import Foundation

/// Shows the category picker for a captured payment. `AppRouter` is the real implementation.
@MainActor
protocol CaptureRouting: AnyObject {
    func open(_ route: AppRoute) async
}

extension AppRouter: CaptureRouting {}

/// Posts the local notification that stands in for the picker when the app cannot come to the
/// foreground. `NotificationClient` is the real notifier; the coordinator only depends on this shape.
protocol FallbackNotifying: Sendable {
    /// Posts one notification addressed to `expense.id`. Throws if it could not be posted. A user
    /// who denied notification permission is handled inside the notifier, not here.
    func postPendingPaymentNotification(for expense: ExpenseSnapshot, presentation: CapturePresentation) async throws
}

/// Does nothing. Used until the real notifier exists, and as the safe default in tests.
struct NoOpFallbackNotifier: FallbackNotifying {
    func postPendingPaymentNotification(for expense: ExpenseSnapshot, presentation: CapturePresentation) async throws {}
}

/// What the app can do about showing the picker right now.
enum ForegroundState: Equatable, Sendable {
    /// The app is already on screen; the picker can be shown directly.
    case active
    /// The app is in the background but the system allows asking to continue in the foreground.
    case canContinue
    /// The system will not allow a transition (for example the intent runs without a UI session).
    case unavailable
}

/// How the user will find the captured payment.
enum CaptureDelivery: Equatable, Sendable {
    case alreadyForeground
    case continuedInForeground
    /// Foreground was unavailable, denied or failed; a notification was posted.
    case notified
    /// Foreground failed and the notification could not be posted. The payment is still pending
    /// in the app and in the badge/Pending Inbox.
    case notificationFailed
}

struct CaptureOutcome: Equatable, Sendable {
    let expenseID: UUID
    let presentation: CapturePresentation
    let delivery: CaptureDelivery
}

/// Failures that mean nothing was stored. Both are shown to the user as a localized intent error.
enum CaptureError: Error, Equatable, LocalizedError {
    /// The store could not be opened, so no picker is shown for an unsaved payment.
    case storeUnavailable
    /// The payment could not be written.
    case saveFailed

    var errorDescription: String? {
        switch self {
        case .storeUnavailable: String(localized: "capture.error.storeUnavailable")
        case .saveFailed: String(localized: "capture.error.saveFailed")
        }
    }
}

/// Turns the four Wallet text fields into a stored pending payment and gets the user to the
/// picker. The payment is committed before any routing, foreground request or notification, so no
/// failure after that point can lose it (design: persistence precedes presentation).
@MainActor
final class CaptureCoordinator {
    typealias RepositoryProvider = @MainActor () async throws -> any ExpenseRepository

    private let repositoryProvider: RepositoryProvider
    private let router: any CaptureRouting
    private let foregroundState: @MainActor () -> ForegroundState
    private let continueInForeground: @MainActor () async throws -> Void
    private let notifier: any FallbackNotifying
    private let clock: @MainActor () -> Date
    private let defaultCurrency: @MainActor () -> CurrencyCode
    private let log: @MainActor (DiagnosticEvent) -> Void

    init(
        repository: @escaping RepositoryProvider,
        router: any CaptureRouting,
        foregroundState: @escaping @MainActor () -> ForegroundState,
        continueInForeground: @escaping @MainActor () async throws -> Void,
        notifier: any FallbackNotifying = NoOpFallbackNotifier(),
        clock: @escaping @MainActor () -> Date = { Date() },
        defaultCurrency: @escaping @MainActor () -> CurrencyCode = { .eur },
        log: @escaping @MainActor (DiagnosticEvent) -> Void = { AppLog.record($0) }
    ) {
        self.repositoryProvider = repository
        self.router = router
        self.foregroundState = foregroundState
        self.continueInForeground = continueInForeground
        self.notifier = notifier
        self.clock = clock
        self.defaultCurrency = defaultCurrency
        self.log = log
    }

    func capture(_ input: CapturedPaymentInput) async throws -> CaptureOutcome {
        // 1. Persist. Nothing is presented if this fails (requirements 6.2, 12.7 design table).
        let repository: any ExpenseRepository
        do {
            repository = try await repositoryProvider()
        } catch {
            log(.storeOpenFailed(code: Self.code(of: error)))
            throw CaptureError.storeUnavailable
        }
        let receipt: CaptureReceipt
        do {
            receipt = try await repository.capture(input, at: clock(), defaultCurrency: defaultCurrency())
        } catch {
            log(.storeSaveFailed(code: Self.code(of: error)))
            throw CaptureError.saveFailed
        }
        let expense = receipt.expense
        let presentation = CapturePresentation(expense: expense, cardName: input.cardName)
        log(.captureSaved(
            hasAmount: expense.money != nil,
            hasMerchant: presentation.merchant != .unknown,
            hasCard: presentation.card != .none
        ))

        // 2. Queue the picker route before asking for the foreground, so a scene that appears
        //    during the transition finds it.
        // 3. Foreground, or the fallback notification. Never throws after the commit.
        let delivery = await deliver(expense: expense, presentation: presentation)
        await router.open(.categoryPicker(expense.id))
        return CaptureOutcome(expenseID: expense.id, presentation: presentation, delivery: delivery)
    }

    private func deliver(expense: ExpenseSnapshot, presentation: CapturePresentation) async -> CaptureDelivery {
        switch foregroundState() {
        case .active:
            return .alreadyForeground
        case .canContinue:
            do {
                try await continueInForeground()
                return .continuedInForeground
            } catch {
                // Denied by the user or failed in the system.
                log(.foregroundUnavailable)
                return .continuedInForeground
            }
        case .unavailable:
            log(.foregroundUnavailable)
        }
        do {
            try await notifier.postPendingPaymentNotification(for: expense, presentation: presentation)
            return .notified
        } catch {
            log(.notificationPostFailed(code: Self.code(of: error)))
            return .notificationFailed
        }
    }

    /// Only a number is logged, never the error text, which may contain payment values.
    private static func code(of error: Error) -> Int {
        (error as NSError).code
    }
}
