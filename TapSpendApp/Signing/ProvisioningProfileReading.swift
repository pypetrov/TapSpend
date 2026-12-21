import Foundation

/// Where the installed build's provisioning profile comes from.
protocol ProvisioningProfileReading: Sendable {
    /// The raw `embedded.mobileprovision`, or nil when the build has none (a Simulator or unsigned build).
    func profileData() -> Data?
}

/// Reads the profile that was embedded in an app bundle when it was signed.
struct BundleProvisioningProfileReader: ProvisioningProfileReading {
    let bundle: Bundle

    init(bundle: Bundle = .main) {
        self.bundle = bundle
    }

    func profileData() -> Data? {
        guard let url = bundle.url(forResource: "embedded", withExtension: "mobileprovision") else { return nil }
        return try? Data(contentsOf: url)
    }
}
