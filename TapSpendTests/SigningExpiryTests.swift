import ExpenseCore
import Foundation
import os
import Testing
@testable import TapSpend

private let signingNow = Date(timeIntervalSince1970: 1_800_000_000)
private let hour: TimeInterval = 3600

/// A profile the way `embedded.mobileprovision` has it: a plist inside bytes the parser must skip.
private func profile(expiringAt date: Date) -> Data {
    let plist = try! PropertyListSerialization.data(fromPropertyList: ["ExpirationDate": date], format: .xml, options: 0)
    return Data("\u{1}\u{2}signature".utf8) + plist + Data("\u{3}".utf8)
}

/// A readable profile (or none), a clock and a recording notification center.
private final class Rig: ProvisioningProfileReading, Sendable {
    private let profile: OSAllocatedUnfairLock<Data?>
    private let clock: OSAllocatedUnfairLock<Date>
    let center = FakeNotificationCenter()

    init(profile: Data?, now: Date = signingNow) {
        self.profile = OSAllocatedUnfairLock(initialState: profile)
        self.clock = OSAllocatedUnfairLock(initialState: now)
    }

    func profileData() -> Data? { profile.withLock { $0 } }
    func install(_ data: Data?) { profile.withLock { $0 = data } }
    func advance(by interval: TimeInterval) { clock.withLock { $0 = $0.addingTimeInterval(interval) } }

    @MainActor
    func model() -> SigningExpiryModel {
        SigningExpiryModel(
            reader: self,
            clock: { [clock] in clock.withLock { $0 } },
            notifier: SigningReminderNotifier(center: center)
        )
    }

    func pendingCount() async -> Int { await center.pending.count }
    func deliveredCount() async -> Int { await center.delivered.count }
}

/// Requirements 19.6 to 19.9: the expiry state read from the embedded profile, and the single
/// `signing-expiry` notification, with profiles and the clock injected.
@MainActor
@Suite("Signing expiry")
struct SigningExpiryTests {
    private static func rig(expiringIn interval: TimeInterval?) -> Rig {
        Rig(profile: interval.map { profile(expiringAt: signingNow.addingTimeInterval($0)) })
    }

    // MARK: - What is shown (19.6, 19.8, 19.9)

    @Test func noProfileHidesEverythingAndLeavesNothingScheduled() async {
        let rig = Self.rig(expiringIn: nil)
        let model = rig.model()
        await model.refresh()
        #expect(model.status == nil)
        #expect(model.reminder == .hidden)
        #expect(await rig.pendingCount() == 0)
        #expect(await rig.deliveredCount() == 0)
    }

    @Test func aProfileThatCannotBeReadCountsAsNoProfile() async {
        let rig = Rig(profile: Data("not a profile".utf8))
        let model = rig.model()
        await model.refresh()
        #expect(model.status == nil && model.reminder == .hidden)
    }

    @Test func outsideFortyEightHoursShowsTheDateButNoReminder() async {
        let rig = Self.rig(expiringIn: 5 * 24 * hour)
        let model = rig.model()
        await model.refresh()
        #expect(model.status?.expiresAt == signingNow.addingTimeInterval(5 * 24 * hour))
        #expect(model.reminder == .hidden)
    }

    @Test func exactlyFortyEightHoursIsStillHidden() async {
        let rig = Self.rig(expiringIn: 48 * hour)
        let model = rig.model()
        await model.refresh()
        #expect(model.reminder == .hidden)
    }

    @Test func insideFortyEightHoursShowsTheTimeLeft() async {
        let rig = Self.rig(expiringIn: 30 * hour)
        let model = rig.model()
        await model.refresh()
        #expect(model.reminder == .expiringSoon(remaining: 30 * hour))
        #expect(model.status != nil)
    }

    @Test func anExpiredProfileShowsExpiredAndKeepsTheDate() async {
        let rig = Self.rig(expiringIn: -hour)
        let model = rig.model()
        await model.refresh()
        #expect(model.reminder == .expired)
        #expect(model.status?.expiresAt == signingNow.addingTimeInterval(-hour))
    }

    @Test func refreshFollowsTheClockAndAReinstalledProfile() async {
        let rig = Self.rig(expiringIn: 49 * hour)
        let model = rig.model()
        await model.refresh()
        #expect(model.reminder == .hidden)
        rig.advance(by: 2 * hour)
        await model.refresh()
        #expect(model.reminder == .expiringSoon(remaining: 47 * hour))
        rig.install(profile(expiringAt: signingNow.addingTimeInterval(8 * 24 * hour)))
        await model.refresh()
        #expect(model.reminder == .hidden)
    }

    // MARK: - The notification (19.7)

    @Test func outsideTheWindowTheNotificationIsScheduledTwentyFourHoursBeforeExpiry() async throws {
        let rig = Self.rig(expiringIn: 5 * 24 * hour)
        await rig.model().refresh()
        let request = try #require(await rig.center.pending[SigningReminderNotifier.identifier])
        #expect(request.fireDate == signingNow.addingTimeInterval(4 * 24 * hour))
        #expect(request.userInfo.isEmpty)
        #expect(await rig.deliveredCount() == 0)
    }

    @Test func insideTheLastTwentyFourHoursItIsShownAtOnce() async throws {
        let rig = Self.rig(expiringIn: 10 * hour)
        await rig.model().refresh()
        let request = try #require(await rig.center.delivered[SigningReminderNotifier.identifier])
        #expect(request.fireDate == nil)
        #expect(await rig.pendingCount() == 0)
    }

    @Test func exactlyTwentyFourHoursBeforeExpiryItIsShownAtOnce() async {
        let rig = Self.rig(expiringIn: 24 * hour)
        await rig.model().refresh()
        #expect(await rig.deliveredCount() == 1)
        #expect(await rig.pendingCount() == 0)
    }

    @Test func anExpiredProfileSchedulesNothingAndClearsTheWaitingNotification() async {
        let rig = Self.rig(expiringIn: 5 * 24 * hour)
        let model = rig.model()
        await model.refresh()
        rig.install(profile(expiringAt: signingNow.addingTimeInterval(-hour)))
        await model.refresh()
        #expect(await rig.pendingCount() == 0)
        #expect(await rig.deliveredCount() == 0)
    }

    @Test func removingTheProfileClearsTheWaitingNotification() async {
        let rig = Self.rig(expiringIn: 5 * 24 * hour)
        let model = rig.model()
        await model.refresh()
        rig.install(nil)
        await model.refresh()
        #expect(await rig.pendingCount() == 0)
    }

    @Test func refreshingAgainReplacesTheNotificationInsteadOfAddingOne() async throws {
        let rig = Self.rig(expiringIn: 5 * 24 * hour)
        let model = rig.model()
        await model.refresh()
        await model.refresh()
        await model.refresh()
        #expect(await rig.pendingCount() == 1)
        #expect(await rig.deliveredCount() == 0)
        // A newer profile moves the one notification instead of adding a second.
        let newExpiry = signingNow.addingTimeInterval(9 * 24 * hour)
        rig.install(profile(expiringAt: newExpiry))
        await model.refresh()
        let request = try #require(await rig.center.pending[SigningReminderNotifier.identifier])
        #expect(await rig.pendingCount() == 1)
        #expect(request.fireDate == newExpiry.addingTimeInterval(-24 * hour))
    }

    @Test func enteringTheWindowReplacesTheWaitingNotificationWithTheImmediateOne() async {
        let rig = Self.rig(expiringIn: 30 * hour)
        let model = rig.model()
        await model.refresh()
        #expect(await rig.pendingCount() == 1)
        rig.advance(by: 10 * hour)
        await model.refresh()
        #expect(await rig.pendingCount() == 0)
        #expect(await rig.deliveredCount() == 1)
    }

    @Test func withoutPermissionNothingIsScheduled() async {
        let rig = Self.rig(expiringIn: 5 * 24 * hour)
        await rig.center.setPermission(.denied)
        await rig.model().refresh()
        #expect(await rig.pendingCount() == 0)
        #expect(await rig.deliveredCount() == 0)
    }

    @Test func aFailingCenterDoesNotBreakTheDisplayedState() async {
        let rig = Self.rig(expiringIn: 30 * hour)
        await rig.center.setAddFails(true)
        let model = rig.model()
        await model.refresh()
        #expect(model.reminder == .expiringSoon(remaining: 30 * hour))
    }

    @Test func thePendingPaymentNotificationsAreSeparateFromTheSigningOne() {
        #expect(!SigningReminderNotifier.identifier.hasPrefix("pending."))
    }

    // MARK: - Wording

    @Test func remainingTimeIsRoundedUpToWholeMinutes() {
        let text = SigningText(locale: Locale(identifier: "en_US"), timeZone: TimeZone(identifier: "UTC")!)
        let almostTwoHours = text.remaining(2 * hour - 30)
        #expect(almostTwoHours.contains("2") && almostTwoHours.contains("hour"))
        #expect(text.remaining(29).contains("1") && text.remaining(29).contains("minute"))
        #expect(text.remaining(47 * hour + 59 * 60).contains("47"))
    }

    @Test func theExpiryDateShowsTheDayAndTime() {
        let text = SigningText(locale: Locale(identifier: "en_US"), timeZone: TimeZone(identifier: "UTC")!)
        // 2027-01-15 15:00 UTC.
        let formatted = text.expiryDate(Date(timeIntervalSince1970: 1_800_025_200))
        #expect(formatted.contains("2027") && formatted.contains("Jan") && formatted.contains("15"))
        #expect(formatted.contains("3:00"))
    }

    @Test func everyCatalogKeyResolvesToRealText() {
        for key in SigningText.catalogKeys {
            let value = Bundle.main.localizedString(forKey: key, value: "MISSING", table: nil)
            #expect(value != "MISSING" && value != key, "\(key)")
        }
    }
}
