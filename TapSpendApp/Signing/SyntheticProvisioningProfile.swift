#if DEBUG
import Foundation

/// A provisioning profile made up for the UI tests, which run in a Simulator that has none:
/// `-tapspend.uiTest.signingProfile <hours>` expires this many hours from launch and `expired` one hour ago.
/// It goes through the same `ProvisioningProfileReading` seam as the real profile, so everything after the
/// read (the parser, the model, the views, the notification) is the production code. A Release build does
/// not contain this type (see `UITestLaunch.signingProfile`).
struct SyntheticProvisioningProfile: ProvisioningProfileReading {
    /// The argument value that stands for a profile that has already expired.
    static let expiredArgument = "expired"
    /// Added to the stated hours, so a launch that takes a few minutes still reads as them once the time
    /// left is rounded up to whole minutes ("30 hours, 29 minutes", not "29 hours, 59 minutes").
    static let slack: TimeInterval = 30 * 60

    let expiresAt: Date

    /// Nil when `argument` is neither `expired` nor a number of hours.
    init?(argument: String, now: Date = Date()) {
        if argument == Self.expiredArgument {
            expiresAt = now.addingTimeInterval(-3600)
        } else if let hours = Double(argument), hours >= 0 {
            expiresAt = now.addingTimeInterval(hours * 3600 + Self.slack)
        } else {
            return nil
        }
    }

    /// A property list with the profile's expiration date, which is all the parser reads.
    func profileData() -> Data? {
        try? PropertyListSerialization.data(fromPropertyList: ["ExpirationDate": expiresAt], format: .xml, options: 0)
    }
}
#endif
