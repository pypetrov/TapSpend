import ExpenseCore
import SwiftUI

/// The reinstall reminder for Home: shown inside 48 hours of expiry, or after it (requirement 19.6).
/// Self-contained, so any screen can host it by passing the model.
struct SigningExpiryBanner: View {
    let model: SigningExpiryModel
    var text = SigningText()

    var body: some View {
        if let detail {
            HStack(spacing: 12) {
                Image(systemName: "arrow.triangle.2.circlepath")
                    .font(.title2)
                    .foregroundStyle(.orange)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("signing.banner.title").font(.headline)
                    Text(detail).font(.subheadline).foregroundStyle(.secondary)
                }
                // Show every line at large text sizes instead of truncating the detail.
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding()
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("overview.signingReminder")
        }
    }

    /// The line under the title, or nil while no reminder is due.
    var detail: String? {
        switch model.reminder {
        case .hidden: nil
        case .expiringSoon(let remaining): text.reminderDetail(remaining: remaining)
        case .expired: String(localized: "signing.banner.expired")
        }
    }
}
