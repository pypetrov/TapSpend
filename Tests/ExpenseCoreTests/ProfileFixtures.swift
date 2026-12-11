import Foundation

/// Builds bytes shaped like an `embedded.mobileprovision`: binary CMS wrapper bytes
/// around an XML property list.
enum ProfileFixtures {
    static func profile(expiring date: Date, prefix: [UInt8] = [0x30, 0x82, 0x0A, 0x1F, 0x06, 0x09],
                        suffix: [UInt8] = [0x00, 0x01, 0xFE, 0xFF]) -> Data {
        let dictionary: [String: Any] = [
            "AppIDName": "TapSpend", "TeamName": "Example Team", "Name": "iOS Team Provisioning Profile",
            "CreationDate": date.addingTimeInterval(-7 * 86_400), "ExpirationDate": date,
            "Entitlements": ["application-identifier": "TEAM.com.example.app"],
        ]
        let xml = try! PropertyListSerialization.data(fromPropertyList: dictionary, format: .xml, options: 0)
        return Data(prefix) + xml + Data(suffix)
    }

    static func plistData(_ dictionary: [String: Any]) -> Data {
        try! PropertyListSerialization.data(fromPropertyList: dictionary, format: .xml, options: 0)
    }
}
