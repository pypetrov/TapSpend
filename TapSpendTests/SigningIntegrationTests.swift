import ExpenseCore
import Foundation
import Testing
@testable import TapSpend

private let hour = SigningFixture.hour
private let signingIdentifier = SigningReminderNotifier.identifier
/// The views' wording in a fixed language and zone, so the expectations do not depend on the machine.
private let englishUTC = SigningText(locale: Locale(identifier: "en_US"), timeZone: TimeZone(identifier: "UTC")!)

/// The banner's line at one distance from expiry.
struct SigningBannerCase: Sendable, CustomTestStringConvertible {
    let expiresIn: TimeInterval
    /// What the line contains, or nil when no banner shows.
    let contains: [String]?
    var testDescription: String { "expires in \(expiresIn / hour) hours" }
}

/// Inside the 48 hour window and outside it, up to and past expiry.
let signingBannerCases = [
    SigningBannerCase(expiresIn: 5 * 24 * hour, contains: nil),
    SigningBannerCase(expiresIn: 48 * hour, contains: nil),
    SigningBannerCase(expiresIn: 48 * hour - 60, contains: ["stops opening in 47 hours", "59 minutes"]),
    SigningBannerCase(expiresIn: 24 * hour, contains: ["stops opening in 24 hours"]),
    SigningBannerCase(expiresIn: 90, contains: ["stops opening in 2 minutes"]),
    SigningBannerCase(expiresIn: -hour, contains: ["TapSpend has expired"]),
]

/// Requirements 19.6 to 19.9 through the real `AppSession` and `AppDependencies`: the profile and the clock are
/// injected, the notification center is the recording fake, and the app "becomes active" the way the scene does.
@MainActor
@Suite("Signing expiry integration")
struct SigningIntegrationTests {
    /// A rig whose session reads `profile`, with the clock at `SigningFixture.now`.
    private static func rig(_ profile: InjectedSigningProfile) async throws -> CaptureRig {
        try await CaptureRig.make(signing: { profile.model(center: $0) })
    }

    // MARK: - Activation refreshes the state and replaces the notification (19.6, 19.7)

    @Test func becomingActiveReadsTheProfileAndSchedulesTheOneNotification() async throws {
        let profile = InjectedSigningProfile(expiringIn: 5 * 24 * hour)
        let rig = try await Self.rig(profile)
        defer { rig.destroy() }
        #expect(rig.session.signing.status == nil)
        await rig.session.sceneBecameActive()
        #expect(rig.session.signing.status?.expiresAt == SigningFixture.now.addingTimeInterval(5 * 24 * hour))
        let request = try #require(await rig.center.pending[signingIdentifier])
        #expect(request.fireDate == SigningFixture.now.addingTimeInterval(4 * 24 * hour))
        #expect(await rig.center.pending.count == 1)
    }

    @Test func eachActivationFollowsTheClockAndAReinstallWithoutAddingASecondNotification() async throws {
        let profile = InjectedSigningProfile(expiringIn: 5 * 24 * hour)
        let rig = try await Self.rig(profile)
        defer { rig.destroy() }
        await rig.session.sceneBecameActive()
        await rig.session.sceneBecameActive()
        #expect(rig.session.signing.reminder == .hidden)
        #expect(await rig.center.pending.count == 1)

        // Time passes into the last 24 hours: the waiting notification becomes the one on screen.
        profile.advance(by: 4 * 24 * hour + hour)
        await rig.session.sceneBecameActive()
        #expect(rig.session.signing.reminder == .expiringSoon(remaining: 23 * hour))
        #expect(await rig.center.pending.isEmpty)
        #expect(await rig.center.delivered.count == 1)

        // Reinstalling gives a far expiry: the reminder goes and the one notification is scheduled again.
        let newExpiry = SigningFixture.now.addingTimeInterval(14 * 24 * hour)
        profile.install(SigningFixture.profile(expiringAt: newExpiry))
        await rig.session.sceneBecameActive()
        #expect(rig.session.signing.reminder == .hidden)
        let request = try #require(await rig.center.pending[signingIdentifier])
        #expect(request.fireDate == newExpiry.addingTimeInterval(-24 * hour))
        #expect(await rig.center.pending.count == 1)
        #expect(await rig.center.delivered.isEmpty)
    }

    @Test func theSigningNotificationAndAPaymentNotificationLeaveEachOtherAlone() async throws {
        let profile = InjectedSigningProfile(expiringIn: 10 * hour)
        let rig = try await CaptureRig.make(foreground: .unavailable, signing: { profile.model(center: $0) })
        defer { rig.destroy() }
        let payment = try await rig.log()
        await rig.session.sceneBecameActive()
        #expect(await rig.center.delivered[signingIdentifier] != nil)
        #expect(await rig.notification(for: payment.expense) != nil)
        _ = try await rig.repository.discard(id: payment.expense.id)
        #expect(await rig.center.delivered[signingIdentifier] != nil)
    }

    // MARK: - No profile, no expiry UI (19.9)

    @Test func withoutAProfileActivationShowsNothingAndNeverAsksTheNotificationCenter() async throws {
        let rig = try await Self.rig(InjectedSigningProfile(nil))
        defer { rig.destroy() }
        await rig.session.sceneBecameActive()
        let signing = rig.session.signing
        #expect(SigningExpiryBanner(model: signing, text: englishUTC).detail == nil)
        #expect(SigningInfoRow(model: signing, text: englishUTC).expiryText == nil)
        #expect(await rig.center.addCount == 0)
        #expect(await rig.center.removedPending.isEmpty)
    }

    @Test func aSessionWithoutInjectedSigningShowsNothing() async throws {
        let rig = try await CaptureRig.make()
        defer { rig.destroy() }
        await rig.session.sceneBecameActive()
        #expect(rig.session.signing.status == nil)
        #expect(SigningExpiryBanner(model: rig.session.signing, text: englishUTC).detail == nil)
        #expect(await rig.center.addCount == 0)
    }

    // MARK: - The views' text (19.6, 19.8)

    @Test(arguments: signingBannerCases)
    func theBannerLineFollowsTheTimeLeft(_ bannerCase: SigningBannerCase) async throws {
        let profile = InjectedSigningProfile(expiringIn: bannerCase.expiresIn)
        let rig = try await Self.rig(profile)
        defer { rig.destroy() }
        await rig.session.sceneBecameActive()
        let line = SigningExpiryBanner(model: rig.session.signing, text: englishUTC).detail
        guard let expected = bannerCase.contains else {
            #expect(line == nil)
            return
        }
        let shown = try #require(line)
        for fragment in expected { #expect(shown.contains(fragment), "\(shown)") }
    }

    @Test func theRowShowsTheExpiryDateInTheSettingsFormatOfTheLocaleAndZone() async throws {
        // 2027-01-16 14:00 UTC, which is 23:00 in Tokyo.
        let rig = try await Self.rig(InjectedSigningProfile(expiringIn: 30 * hour))
        defer { rig.destroy() }
        await rig.session.sceneBecameActive()
        let utc = try #require(SigningInfoRow(model: rig.session.signing, text: englishUTC).expiryText)
        #expect(utc.contains("Jan 16, 2027") && utc.contains("2:00") && utc.contains("PM"), "\(utc)")
        let tokyoText = SigningText(locale: Locale(identifier: "en_US"), timeZone: TimeZone(identifier: "Asia/Tokyo")!)
        let tokyo = try #require(SigningInfoRow(model: rig.session.signing, text: tokyoText).expiryText)
        #expect(tokyo.contains("Jan 16, 2027") && tokyo.contains("11:00") && tokyo.contains("PM"), "\(tokyo)")
    }
}
