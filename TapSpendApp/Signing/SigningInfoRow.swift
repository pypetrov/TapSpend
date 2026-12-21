import SwiftUI

/// The Signing_Expiry date for Settings (requirement 19.8). Absent when the build has no readable
/// profile (requirement 19.9). Self-contained, so any list can host it by passing the model.
struct SigningInfoRow: View {
    let model: SigningExpiryModel
    var text = SigningText()

    var body: some View {
        if let expiryText {
            LabeledContent {
                Text(expiryText)
            } label: {
                Text("signing.row.label")
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("settings.signingExpiry")
        }
    }
    /// The expiry date as Settings shows it, or nil while the build has no readable profile.
    var expiryText: String? {
        model.status.map { text.expiryDate($0.expiresAt) }
    }
}
