import ExpenseCore
import Foundation
import Testing
@testable import TapSpend

private let signingNow = SigningFixture.now
private let hour = SigningFixture.hour

/// A readable profile (or none), a clock and a recording notification center.
private struct Rig: Sendable {
    let source: InjectedSigningProfile
    let center = FakeNotificationCenter()

    init(profile: Data?) {
        source = InjectedSigningProfile(profile)
    }

    func install(_ data: Data?) { source.install(data) }
    func advance(by interval: TimeInterval) { source.advance(by: interval) }

    @MainActor
    func model() -> SigningExpiryModel { source.model(center: center) }

    func pendingCount() async -> Int { await center.pending.count }
    func deliveredCount() async -> Int { await center.delivered.count }
}

/// Requirements 19.6 to 19.9: the expiry state read from the embedded profile, and the single
/// `signing-expiry` notification, with profiles and the clock injected.
@MainActor
@Suite("Signing expiry")
struct SigningExpiryTests {
    private static func rig(expiringIn interval: TimeInterval?) -> Rig {
        Rig(profile: interval.map(SigningFixture.profile(expiringIn:)))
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
        rig.install(SigningFixture.profile(expiringIn: 8 * 24 * hour))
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
        rig.install(SigningFixture.profile(expiringIn: -hour))
        await model.refresh()
        #expect(await rig.pendingCount() == 0)
        #expect(await rig.deliveredCount() == 0)
    }

    @Test func withoutAProfileTheNotificationCenterIsNotAsked() async {
        let rig = Self.rig(expiringIn: nil)
        await rig.model().refresh()
        #expect(await rig.center.addCount == 0)
        #expect(await rig.center.removedPending.isEmpty)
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
        rig.install(SigningFixture.profile(expiringAt: newExpiry))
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
