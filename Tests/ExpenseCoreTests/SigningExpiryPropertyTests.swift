import Foundation
import PropertyBased
import Testing
@testable import ExpenseCore

/// Feature: apple-pay-expense-tracker, Property 16: Signing-expiry threshold invariant.
/// Validates: Requirements 18.4, 19.6.
@Suite("Property 16: signing-expiry threshold invariant")
struct SigningExpiryPropertyTests {
    private static let hour = 3600
    /// Seconds-remaining values that sit exactly on, or one second either side of, a threshold.
    private static let boundaryOffsets: [Int] = [
        -1, 0, 1,
        24 * hour - 1, 24 * hour, 24 * hour + 1,
        48 * hour - 1, 48 * hour, 48 * hour + 1,
    ]

    /// Random bytes for the CMS wrapper; "<" is replaced so the bytes can never form a marker.
    private static let wrapperBytes = Gen.uint8().array(of: 0...64).map { bytes in bytes.map { $0 == 0x3C ? 0x3D : $0 } }

    @Test func extractionIsExactAndTheReminderStateFollowsTheThresholds() async {
        let input = zip(
            Gen.int(in: 1_600_000_000...2_300_000_000),                  // expiry, whole seconds
            Self.wrapperBytes, Self.wrapperBytes,
            Gen.int(in: -400 * Self.hour ... 400 * Self.hour),           // random seconds remaining
            Gen.bool,                                                    // use a boundary instead
            Gen.int(in: 0...(Self.boundaryOffsets.count - 1))
        )
        await propertyCheck(count: 500, input: input) { expirySeconds, prefix, suffix, randomRemaining, useBoundary, boundaryIndex in
            let expiry = Date(timeIntervalSince1970: TimeInterval(expirySeconds))
            let profile = ProfileFixtures.profile(expiring: expiry, prefix: prefix, suffix: suffix)

            // Extraction returns exactly the expiration date.
            let extracted = ProvisioningProfileParser().expirationDate(from: profile)
            #expect(extracted == expiry)
            guard let extracted else { return }

            let remaining = useBoundary ? Self.boundaryOffsets[boundaryIndex] : randomRemaining
            let now = extracted.addingTimeInterval(-TimeInterval(remaining))
            let policy = ReinstallReminderPolicy()

            // Reminder state: hidden iff at least 48h remain; expired at or after expiry.
            let state = policy.state(now: now, expiresAt: extracted)
            if remaining >= 48 * Self.hour {
                #expect(state == .hidden, "remaining \(remaining)s")
            } else if remaining > 0 {
                #expect(state == .expiringSoon(remaining: TimeInterval(remaining)), "remaining \(remaining)s")
            } else {
                #expect(state == .expired, "remaining \(remaining)s")
            }

            // Notification plan: none once expired, immediate inside the last 24h, otherwise at expiry - 24h.
            let plan = policy.notificationPlan(now: now, expiresAt: extracted)
            if remaining <= 0 {
                #expect(plan == .none)
            } else if remaining <= 24 * Self.hour {
                #expect(plan == .immediately)
            } else {
                #expect(plan == .scheduled(extracted.addingTimeInterval(-TimeInterval(24 * Self.hour))))
            }
        }
    }
}
