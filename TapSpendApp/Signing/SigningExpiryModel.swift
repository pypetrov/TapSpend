import ExpenseCore
import Foundation
import Observation

/// What the signing views show: when the installed build expires and whether to remind the user.
/// `refresh()` reads the embedded profile again, so the app calls it each time it becomes active.
@MainActor
@Observable
final class SigningExpiryModel {
    typealias Clock = @Sendable () -> Date

    /// Nil when the build has no readable profile; every expiry view then stays hidden (requirement 19.9).
    private(set) var status: SigningStatus?
    private(set) var reminder: ReinstallReminderState = .hidden

    @ObservationIgnored private let reader: any ProvisioningProfileReading
    @ObservationIgnored private let clock: Clock
    @ObservationIgnored private let notifier: SigningReminderNotifier?
    @ObservationIgnored private let policy = ReinstallReminderPolicy()

    /// `notifier` is nil where no notification may be scheduled.
    init(
        reader: any ProvisioningProfileReading,
        clock: @escaping Clock = { Date() },
        notifier: SigningReminderNotifier? = nil
    ) {
        self.reader = reader
        self.clock = clock
        self.notifier = notifier
    }

    /// A model over this build's own profile (a profile the UI tests made up, in a Debug build), scheduling
    /// through the real notification center.
    static func live() -> SigningExpiryModel {
        SigningExpiryModel(
            reader: UITestLaunch.signingProfile ?? BundleProvisioningProfileReader(),
            notifier: SigningReminderNotifier(center: SystemNotificationCenter())
        )
    }

    /// A model that never finds a profile, for sessions that must not read the bundle or notify (tests).
    static func unavailable() -> SigningExpiryModel {
        SigningExpiryModel(reader: NoProvisioningProfile())
    }

    /// Reads the profile and updates what the views show at once, then replaces the reinstall notification.
    func refresh() async {
        let now = clock()
        let status = SigningStatus(profileData: reader.profileData())
        self.status = status
        reminder = status.map { policy.state(now: now, expiresAt: $0.expiresAt) } ?? .hidden
        // Without a profile (a Simulator or unsigned build) there is nothing to remind about, so
        // the notification center is not asked anything.
        guard let status else { return }
        await notifier?.sync(status: status, now: now)
    }
}

private struct NoProvisioningProfile: ProvisioningProfileReading {
    func profileData() -> Data? { nil }
}
