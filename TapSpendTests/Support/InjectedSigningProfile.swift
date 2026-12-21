import Foundation
import os
@testable import TapSpend

/// Fixed times for the signing tests.
enum SigningFixture {
    /// 2027-01-15 08:00 UTC.
    static let now = Date(timeIntervalSince1970: 1_800_000_000)
    static let hour: TimeInterval = 3600

    /// A profile the way `embedded.mobileprovision` has it: a plist inside bytes the parser must skip.
    static func profile(expiringAt date: Date) -> Data {
        let plist = try! PropertyListSerialization.data(fromPropertyList: ["ExpirationDate": date], format: .xml, options: 0)
        return Data("\u{1}\u{2}signature".utf8) + plist + Data("\u{3}".utf8)
    }

    /// A profile that expires `interval` seconds after `now`.
    static func profile(expiringIn interval: TimeInterval) -> Data {
        profile(expiringAt: now.addingTimeInterval(interval))
    }
}

/// The profile and the clock behind a `SigningExpiryModel`, both changeable by the test: a reinstall is
/// `install`, the passing of time is `advance`.
final class InjectedSigningProfile: ProvisioningProfileReading, Sendable {
    private let profile: OSAllocatedUnfairLock<Data?>
    private let clock: OSAllocatedUnfairLock<Date>

    /// No profile when `data` is nil, which is what an unsigned Simulator build has.
    init(_ data: Data?, now: Date = SigningFixture.now) {
        profile = OSAllocatedUnfairLock(initialState: data)
        clock = OSAllocatedUnfairLock(initialState: now)
    }

    /// A profile that expires `interval` seconds after `SigningFixture.now`, or none when nil.
    convenience init(expiringIn interval: TimeInterval?) {
        self.init(interval.map(SigningFixture.profile(expiringIn:)))
    }

    func profileData() -> Data? { profile.withLock { $0 } }
    func install(_ data: Data?) { profile.withLock { $0 = data } }
    func advance(by interval: TimeInterval) { clock.withLock { $0 = $0.addingTimeInterval(interval) } }

    /// A model that reads this profile and clock and schedules through `center`.
    @MainActor
    func model(center: FakeNotificationCenter) -> SigningExpiryModel {
        SigningExpiryModel(
            reader: self,
            clock: { [clock] in clock.withLock { $0 } },
            notifier: SigningReminderNotifier(center: center)
        )
    }
}
