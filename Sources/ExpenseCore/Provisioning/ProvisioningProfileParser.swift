import Foundation

/// Reads the expiration date from an app's embedded provisioning profile.
///
/// An `embedded.mobileprovision` file is a CMS-signed wrapper around an XML property
/// list. The wrapper bytes are irrelevant here: the plist is found by its markers, and a
/// profile that is missing or unreadable (for example a Simulator build) yields nil.
public struct ProvisioningProfileParser: Sendable {
    public init() {}

    private static let plistStart = Data("<?xml".utf8)
    private static let plistEnd = Data("</plist>".utf8)

    public func expirationDate(from profileData: Data) -> Date? {
        guard let start = profileData.range(of: Self.plistStart),
              let end = profileData.range(of: Self.plistEnd, in: start.lowerBound..<profileData.endIndex)
        else { return nil }
        let plist = profileData.subdata(in: start.lowerBound..<end.upperBound)
        guard let object = try? PropertyListSerialization.propertyList(from: plist, options: [], format: nil),
              let dictionary = object as? [String: Any]
        else { return nil }
        return dictionary["ExpirationDate"] as? Date
    }
}

/// When the installed build stops working.
public struct SigningStatus: Equatable, Sendable {
    public let expiresAt: Date

    public init(expiresAt: Date) {
        self.expiresAt = expiresAt
    }

    /// Nil when no readable profile is embedded, so the UI can hide everything (requirement 19.9).
    public init?(profileData: Data?, parser: ProvisioningProfileParser = ProvisioningProfileParser()) {
        guard let profileData, let date = parser.expirationDate(from: profileData) else { return nil }
        self.expiresAt = date
    }
}
