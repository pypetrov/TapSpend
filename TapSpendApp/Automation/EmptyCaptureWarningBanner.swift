import SwiftUI
/// Shown on Home while the latest automated capture carried no payment details (requirement 23.3). The
/// "Fix setup" button opens the Automation Guide (23.4). The message is one accessibility element with the
/// whole text, and the button is its own element after it.
struct EmptyCaptureWarningBanner: View {
    let onFix: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.title2)
                    .foregroundStyle(.orange)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("automation.emptyCapture.title").font(.headline)
                    Text("automation.emptyCapture.detail").font(.subheadline).foregroundStyle(.secondary)
                }
                // Show every line at large text sizes instead of truncating the detail.
                .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("overview.emptyCaptureWarning")
            Button("automation.emptyCapture.fix", action: onFix)
                .buttonStyle(.borderedProminent)
                .tint(.orange)
                .accessibilityHint(Text("automation.emptyCapture.fix.hint"))
                .accessibilityIdentifier("overview.emptyCaptureWarning.fix")
        }
        .bannerCard()
    }
}
