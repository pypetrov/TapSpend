import Foundation
import Testing
@testable import ExpenseCore

private let expiry = Date(timeIntervalSince1970: 1_800_000_000)
private let hour: TimeInterval = 3600

@Suite("Provisioning profile parsing")
struct ProfileParsingTests {
    private let parser = ProvisioningProfileParser()

    @Test func readsTheExpirationDateFromAWrappedProfile() {
        #expect(parser.expirationDate(from: ProfileFixtures.profile(expiring: expiry)) == expiry)
    }

    @Test func wrapperBytesDoNotMatter() {
        let big = [UInt8](repeating: 0xAB, count: 4096)
        #expect(parser.expirationDate(from: ProfileFixtures.profile(expiring: expiry, prefix: big, suffix: big)) == expiry)
        #expect(parser.expirationDate(from: ProfileFixtures.profile(expiring: expiry, prefix: [], suffix: [])) == expiry)
    }

    @Test func absentProfileGivesNil() {
        // Simulator builds and unsigned builds have no embedded profile at all.
        #expect(parser.expirationDate(from: Data()) == nil)
        #expect(SigningStatus(profileData: nil) == nil)
    }

    @Test func garbageGivesNil() {
        #expect(parser.expirationDate(from: Data([0x00, 0x01, 0x02, 0x03])) == nil)
        #expect(parser.expirationDate(from: Data("no property list here".utf8)) == nil)
    }

    @Test func malformedPlistGivesNil() {
        #expect(parser.expirationDate(from: Data("<?xml version=\"1.0\"?><plist><dict><key>".utf8)) == nil)
        #expect(parser.expirationDate(from: Data("<?xml this is not a plist </plist>".utf8)) == nil)
    }

    @Test func endMarkerBeforeStartMarkerGivesNil() {
        #expect(parser.expirationDate(from: Data("</plist> then <?xml".utf8)) == nil)
    }

    @Test func missingOrWrongTypedExpirationGivesNil() {
        #expect(parser.expirationDate(from: ProfileFixtures.plistData(["Name": "x"])) == nil)
        #expect(parser.expirationDate(from: ProfileFixtures.plistData(["ExpirationDate": "2027-01-01"])) == nil)
        #expect(parser.expirationDate(from: ProfileFixtures.plistData(["ExpirationDate": 12345])) == nil)
    }

    @Test func signingStatusRequiresAReadableProfile() {
        #expect(SigningStatus(profileData: ProfileFixtures.profile(expiring: expiry)) == SigningStatus(expiresAt: expiry))
        #expect(SigningStatus(profileData: Data([1, 2, 3])) == nil)
    }
}

@Suite("Reinstall reminder policy")
struct ReminderPolicyTests {
    private let policy = ReinstallReminderPolicy()

    @Test func exactlyFortyEightHoursIsStillHidden() {
        #expect(policy.state(now: expiry.addingTimeInterval(-48 * hour), expiresAt: expiry) == .hidden)
        #expect(policy.state(now: expiry.addingTimeInterval(-5 * 24 * hour), expiresAt: expiry) == .hidden)
    }

    @Test func oneSecondInsideTheWindowShowsTheReminder() {
        let now = expiry.addingTimeInterval(-48 * hour + 1)
        #expect(policy.state(now: now, expiresAt: expiry) == .expiringSoon(remaining: 48 * hour - 1))
    }

    @Test func remainingTimeIsReported() {
        #expect(policy.state(now: expiry.addingTimeInterval(-90), expiresAt: expiry) == .expiringSoon(remaining: 90))
        #expect(policy.state(now: expiry.addingTimeInterval(-1), expiresAt: expiry) == .expiringSoon(remaining: 1))
    }

    @Test func expiryInstantAndLaterAreExpired() {
        #expect(policy.state(now: expiry, expiresAt: expiry) == .expired)
        #expect(policy.state(now: expiry.addingTimeInterval(1), expiresAt: expiry) == .expired)
        #expect(policy.state(now: expiry.addingTimeInterval(30 * 86_400), expiresAt: expiry) == .expired)
    }

    @Test func notificationIsScheduledTwentyFourHoursBeforeExpiry() {
        let now = expiry.addingTimeInterval(-6 * 24 * hour)
        #expect(policy.notificationPlan(now: now, expiresAt: expiry) == .scheduled(expiry.addingTimeInterval(-24 * hour)))
    }

    @Test func exactlyTwentyFourHoursLeftNotifiesImmediately() {
        #expect(policy.notificationPlan(now: expiry.addingTimeInterval(-24 * hour), expiresAt: expiry) == .immediately)
        // One second earlier it is still in the future.
        let earlier = expiry.addingTimeInterval(-24 * hour - 1)
        #expect(policy.notificationPlan(now: earlier, expiresAt: expiry) == .scheduled(expiry.addingTimeInterval(-24 * hour)))
    }

    @Test func insideTheFinalDayNotifiesImmediately() {
        #expect(policy.notificationPlan(now: expiry.addingTimeInterval(-3 * hour), expiresAt: expiry) == .immediately)
        #expect(policy.notificationPlan(now: expiry.addingTimeInterval(-1), expiresAt: expiry) == .immediately)
    }

    @Test func nothingIsScheduledOnceExpired() {
        #expect(policy.notificationPlan(now: expiry, expiresAt: expiry) == .none)
        #expect(policy.notificationPlan(now: expiry.addingTimeInterval(10), expiresAt: expiry) == .none)
    }
}
