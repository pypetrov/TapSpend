import SwiftUI
/// Home's pending banner (requirement 11.1): how many payments need a category, as a button that
/// opens the Pending Inbox. Home shows it only while at least one payment is pending.
struct PendingBannerView: View {
    let count: Int
    /// The accessibility identifier; the Activity tab uses its own.
    var identifier = "overview.pending"
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: "tray.full")
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)
                Text(verbatim: PendingText.banner(count: count))
                    .textRole(.rowTitle)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                Image(systemName: "chevron.forward")
                    .font(TextRole.rowMeta.font.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            .padding()
            .frame(maxWidth: .infinity)
            .background(.tint.opacity(0.12), in: .rect(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
    }
}
